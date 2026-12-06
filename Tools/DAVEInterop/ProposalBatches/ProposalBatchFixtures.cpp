// copyright:begin
// File: Tools/DAVEInterop/ProposalBatches/ProposalBatchFixtures.cpp
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

#include <gtest/gtest.h>

#include <cstdint>
#include <initializer_list>
#include <memory>
#include <string>
#include <variant>
#include <vector>

#include "external_sender.h"
#include "mls/session.h"

namespace discord::dave::test {
namespace {

constexpr ProtocolVersion kVersion = 1;
constexpr uint64_t kGroup = 1234567890;
constexpr uint32_t kEstablishedEpoch = 1;
const std::string kCreator = "1001";
const std::string kPeer = "1002";
const std::string kFirst = "1003";
const std::string kSecond = "1004";
const std::string kThird = "1005";

using WireBytes = std::vector<uint8_t>;
using References = std::vector<::mlspp::ProposalRef>;

/// Owns synthetic key material and records rejection reasons without emitting wire bytes.
struct Participant {
    /// Initializes a synthetic participant with the declared trusted external sender.
    Participant(const std::string& user, ExternalSender& sender)
      : session(nullptr, "", [this](const std::string&, const std::string& reason) {
          failures.push_back(reason);
      })
    {
        session.Init(kVersion, kGroup, user, transientKey);
        session.SetExternalSender(sender.GetMarshalledExternalSender());
    }

    std::vector<std::string> failures;
    std::shared_ptr<::mlspp::SignaturePrivateKey> transientKey;
    mls::Session session;
};

/// Combines authenticated append entries without re-signing or changing their order.
WireBytes Append(std::initializer_list<WireBytes> batches)
{
    std::vector<::mlspp::MLSMessage> messages;
    for (const auto& batch : batches) {
        const auto batchMessages = ExternalSender::ParseProposals(batch);
        messages.insert(messages.end(), batchMessages.begin(), batchMessages.end());
    }
    ::mlspp::tls::ostream stream;
    stream << false << messages;
    return stream.bytes();
}

/// Reads the proposal references encoded by the reference sender's revocation helper.
References RevokedReferences(const WireBytes& revocation)
{
    ::mlspp::tls::istream stream(revocation);
    bool isRevoke = false;
    References references;
    stream >> isRevoke >> references;
    EXPECT_TRUE(isRevoke);
    EXPECT_TRUE(stream.empty());
    return references;
}

/// Extracts a candidate's reference-only proposals in delivery order.
References CommitReferences(const WireBytes& message)
{
    const auto parsed = ::mlspp::tls::get<::mlspp::MLSMessage>(message);
    const auto& publicMessage = ::mlspp::tls::var::get<::mlspp::PublicMessage>(parsed.message);
    const auto authenticated = publicMessage.authenticated_content();
    const auto& commit = ::mlspp::tls::var::get<::mlspp::Commit>(authenticated.content.content);
    References references;
    for (const auto& proposal : commit.proposals) {
        references.push_back(::mlspp::tls::var::get<::mlspp::ProposalRef>(proposal.content));
    }
    return references;
}

/// Establishes epoch one between a creator and peer via reference Commit and Welcome.
void EstablishGroup(ExternalSender& sender, Participant& creator, Participant& peer)
{
    creator.session.AddRecognizedUser(kPeer);
    peer.session.AddRecognizedUser(kCreator);
    const auto add = sender.ProposeAdd(0, peer.session.GetMarshalledKeyPackage());
    const auto response = creator.session.ProcessProposals(add);
    ASSERT_TRUE(response.has_value());
    const auto [commit, welcome] = sender.SplitCommitWelcome(*response);
    ASSERT_TRUE(std::holds_alternative<RosterMap>(creator.session.ProcessCommit(commit)));
    ASSERT_TRUE(peer.session.ProcessWelcome(welcome).has_value());
}

/// Verifies ordered coverage for a three-entry append, then revokes two entries atomically.
TEST(DKIT10ProposalBatches, MultiEntryAppendAndRevokeKeepsOrderedCoverage)
{
    ExternalSender sender(kVersion, kGroup);
    Participant creator(kCreator, sender), peer(kPeer, sender);
    Participant first(kFirst, sender), second(kSecond, sender), third(kThird, sender);
    ASSERT_NO_FATAL_FAILURE(EstablishGroup(sender, creator, peer));
    for (const auto& user : {kFirst, kSecond, kThird}) {
        creator.session.AddRecognizedUser(user);
    }

    const auto addFirst = sender.ProposeAdd(kEstablishedEpoch, first.session.GetMarshalledKeyPackage());
    const auto addSecond = sender.ProposeAdd(kEstablishedEpoch, second.session.GetMarshalledKeyPackage());
    const auto addThird = sender.ProposeAdd(kEstablishedEpoch, third.session.GetMarshalledKeyPackage());
    const auto fullBatch = Append({addFirst, addSecond, addThird});
    const auto aggregated = creator.session.ProcessProposals(fullBatch);
    ASSERT_TRUE(aggregated.has_value());
    EXPECT_EQ(CommitReferences(sender.SplitCommitWelcome(*aggregated).first),
              RevokedReferences(sender.Revoke(fullBatch)));

    const auto retained = creator.session.ProcessProposals(sender.Revoke(Append({addSecond, addFirst})));
    ASSERT_TRUE(retained.has_value());
    const auto selected = sender.SplitCommitWelcome(*retained).first;
    EXPECT_EQ(CommitReferences(selected), RevokedReferences(sender.Revoke(addThird)));
    const auto result = creator.session.ProcessCommit(selected);
    const auto* roster = std::get_if<RosterMap>(&result);
    ASSERT_NE(roster, nullptr);
    EXPECT_EQ(roster->size(), 1u);
    EXPECT_EQ(roster->count(std::stoull(kThird)), 1u);
    EXPECT_TRUE(creator.failures.empty());
}

/// Selects the exact earlier Commit after a revoke with an unknown last entry.
TEST(DKIT10ProposalBatches, LateRevocationPreservesEarlierCommit)
{
    ExternalSender sender(kVersion, kGroup);
    Participant creator(kCreator, sender), peer(kPeer, sender);
    Participant first(kFirst, sender), second(kSecond, sender);
    ASSERT_NO_FATAL_FAILURE(EstablishGroup(sender, creator, peer));
    creator.session.AddRecognizedUser(kFirst);
    creator.session.AddRecognizedUser(kSecond);

    const auto known = sender.ProposeAdd(kEstablishedEpoch, first.session.GetMarshalledKeyPackage());
    const auto unknown = sender.ProposeAdd(kEstablishedEpoch, second.session.GetMarshalledKeyPackage());
    const auto earlier = creator.session.ProcessProposals(known);
    ASSERT_TRUE(earlier.has_value());

    EXPECT_FALSE(creator.session.ProcessProposals(sender.Revoke(Append({known, unknown}))).has_value());
    ASSERT_EQ(creator.failures.size(), 1u);
    EXPECT_EQ(creator.failures.back(), "Unrecognized proposal revocation");

    const auto selected = sender.SplitCommitWelcome(*earlier).first;
    const auto result = creator.session.ProcessCommit(selected);
    const auto* roster = std::get_if<RosterMap>(&result);
    ASSERT_NE(roster, nullptr);
    EXPECT_EQ(roster->size(), 1u);
    EXPECT_EQ(roster->count(std::stoull(kFirst)), 1u);
}

/// Checks no-output acceptance of empty operations and exact reference coverage after empty revoke.
TEST(DKIT10ProposalBatches, EmptyRevokeMatchesQueueAndFreshCandidateBehavior)
{
    ExternalSender sender(kVersion, kGroup);
    Participant creator(kCreator, sender), peer(kPeer, sender), first(kFirst, sender);
    ASSERT_NO_FATAL_FAILURE(EstablishGroup(sender, creator, peer));

    const auto emptyAppend = Append({});
    const auto emptyRevoke = sender.Revoke(emptyAppend);
    EXPECT_FALSE(creator.session.ProcessProposals(emptyAppend).has_value());
    EXPECT_FALSE(creator.session.ProcessProposals(emptyRevoke).has_value());
    EXPECT_TRUE(creator.failures.empty());

    creator.session.AddRecognizedUser(kFirst);
    const auto add = sender.ProposeAdd(kEstablishedEpoch, first.session.GetMarshalledKeyPackage());
    const auto earlier = creator.session.ProcessProposals(add);
    ASSERT_TRUE(earlier.has_value());
    const auto recommit = creator.session.ProcessProposals(emptyRevoke);
    ASSERT_TRUE(recommit.has_value());
    const auto selected = sender.SplitCommitWelcome(*recommit).first;
    EXPECT_NE(selected, sender.SplitCommitWelcome(*earlier).first);
    EXPECT_EQ(CommitReferences(selected), RevokedReferences(sender.Revoke(add)));
    EXPECT_TRUE(std::holds_alternative<RosterMap>(creator.session.ProcessCommit(selected)));
    EXPECT_TRUE(creator.failures.empty());
}

/// Authenticates two distinct references to the same KeyPackage and proves failed construction rolls back.
TEST(DKIT10ProposalBatches, CandidateConstructionFailurePreservesEarlierCommit)
{
    ExternalSender sender(kVersion, kGroup);
    Participant creator(kCreator, sender), peer(kPeer, sender);
    Participant first(kFirst, sender), second(kSecond, sender);
    ASSERT_NO_FATAL_FAILURE(EstablishGroup(sender, creator, peer));
    creator.session.AddRecognizedUser(kFirst);
    creator.session.AddRecognizedUser(kSecond);

    const auto valid = sender.ProposeAdd(kEstablishedEpoch, first.session.GetMarshalledKeyPackage());
    const auto earlier = creator.session.ProcessProposals(valid);
    ASSERT_TRUE(earlier.has_value());
    const auto reusedPackage = second.session.GetMarshalledKeyPackage();
    const auto firstAdd = sender.ProposeAdd(kEstablishedEpoch, reusedPackage);
    const auto secondAdd = sender.ProposeAdd(kEstablishedEpoch, reusedPackage);
    ASSERT_NE(RevokedReferences(sender.Revoke(firstAdd)), RevokedReferences(sender.Revoke(secondAdd)));

    EXPECT_FALSE(creator.session.ProcessProposals(Append({firstAdd, secondAdd})).has_value());
    ASSERT_EQ(creator.failures.size(), 1u);
    EXPECT_EQ(creator.failures.back(), "Invalid proposal list");
    const auto result = creator.session.ProcessCommit(sender.SplitCommitWelcome(*earlier).first);
    const auto* roster = std::get_if<RosterMap>(&result);
    ASSERT_NE(roster, nullptr);
    EXPECT_EQ(roster->size(), 1u);
    EXPECT_EQ(roster->count(std::stoull(kFirst)), 1u);
}

/// Verifies the reference's removed participant refuses its local batch and the later peer selection.
TEST(DKIT10ProposalBatches, RemovedParticipantRefusesSelectedPeerCommit)
{
    ExternalSender sender(kVersion, kGroup);
    Participant creator(kCreator, sender), peer(kPeer, sender);
    ASSERT_NO_FATAL_FAILURE(EstablishGroup(sender, creator, peer));

    const auto removePeer = sender.ProposeRemove(kEstablishedEpoch, 1);
    EXPECT_FALSE(peer.session.ProcessProposals(removePeer).has_value());
    ASSERT_EQ(peer.failures.size(), 1u);
    EXPECT_EQ(peer.failures.back(), "Invalid proposal");

    const auto candidate = creator.session.ProcessProposals(removePeer);
    ASSERT_TRUE(candidate.has_value());
    const auto [selected, welcome] = sender.SplitCommitWelcome(*candidate);
    EXPECT_TRUE(welcome.empty());
    EXPECT_TRUE(std::holds_alternative<RosterMap>(creator.session.ProcessCommit(selected)));
    EXPECT_TRUE(std::holds_alternative<failed_t>(peer.session.ProcessCommit(selected)));
    ASSERT_EQ(peer.failures.size(), 2u);
    EXPECT_EQ(peer.failures.back(), "ProcessCommit called without queued proposals");
}

/// Captures the reference's acceptance of one trailing byte after a complete append vector.
TEST(DKIT10ProposalBatches, TrailingByteAfterAppendVectorStillCommits)
{
    ExternalSender sender(kVersion, kGroup);
    Participant creator(kCreator, sender), peer(kPeer, sender), first(kFirst, sender);
    ASSERT_NO_FATAL_FAILURE(EstablishGroup(sender, creator, peer));
    creator.session.AddRecognizedUser(kFirst);

    const auto add = sender.ProposeAdd(kEstablishedEpoch, first.session.GetMarshalledKeyPackage());
    auto withTrailingByte = add;
    withTrailingByte.push_back(0xA5);
    const auto candidate = creator.session.ProcessProposals(withTrailingByte);
    ASSERT_TRUE(candidate.has_value());
    const auto selected = sender.SplitCommitWelcome(*candidate).first;
    EXPECT_EQ(CommitReferences(selected), RevokedReferences(sender.Revoke(add)));
    EXPECT_TRUE(std::holds_alternative<RosterMap>(creator.session.ProcessCommit(selected)));
    EXPECT_TRUE(creator.failures.empty());
}

} // namespace
} // namespace discord::dave::test
