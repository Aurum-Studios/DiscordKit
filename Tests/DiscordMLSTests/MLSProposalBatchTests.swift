// File: Tests/DiscordMLSTests/MLSProposalBatchTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Crypto
import Foundation
import Testing
@testable import DiscordMLS

/// Exercises proposal state, wire output and cancellation at the MLS transaction boundary.
@Suite struct MLSProposalBatchTests {
    /// Selects which policy limit rejects the last entry of a batch.
    enum ProposalLimit: CaseIterable, Equatable, Sendable {
        /// The last entry exceeds the allowed number of retained proposals.
        case count
        /// The last entry exceeds the aggregate bytes of retained proposals.
        case bytes
        /// The last entry exceeds the per-message wire budget.
        case message
    }

    /// Distinguishes a fixture encoder failure from supported wire-budget refusal.
    private struct UnexpectedEncodingFailure: Error {}

    /// Exact group claimed by the authenticated synthetic delivery service.
    private let groupID = Data("proposal-batch".utf8)
    /// Synthetic delivery-signing scalar shared only by these fixtures.
    private let externalKey = Data(repeating: 9, count: 32)

    /// Creates three distinct signed Add proposals for authorized users 2–4.
    /// - Returns: The trusted sender, signed packages and external messages in delivery order.
    ///   The second proposal has padding in its authenticated data for exact byte-budget tests.
    /// - Throws: A fixture key, credential or message construction error.
    private func fixture() throws -> (sender: MLSExternalSender, packages: [MLSKeyPackage], proposals: [Data]) {
        let key = try P256.Signing.PrivateKey(rawRepresentation: externalKey)
        let sender = try MLSExternalSender(
            signatureKey: key.publicKey.x963Representation,
            credential: MLSCredential(identity: Data("gateway".utf8))
        )
        let packages = try (2...4).map { try MLSKeyPackageOwner(userID: UInt64($0)).keyPackage }
        let proposals = try packages.enumerated().map { index, package in
            try MLSProposal.add(package).externalMessage(
                groupID: groupID, epoch: 0, signaturePrivateKey: externalKey,
                authenticatedData: index == 1 ? Data(count: 600) : Data()
            )
        }
        return (sender, packages, proposals)
    }

    /// Derives a signed test message's RFC proposal reference.
    /// - Parameter bytes: Complete external public proposal from the fixture.
    /// - Returns: Reference used in the matching prepared Commit.
    /// - Throws: A wire decoding or reference derivation error.
    private func reference(for bytes: Data) throws -> Data {
        let message = try MLSPublicMessage.decode(bytes)
        return try MLSCipherSuite2.refHash(
            label: "MLS 1.0 Proposal Reference", value: message.authenticatedContent()
        )
    }

    /// Checks the visible group state and compares the exact retained Commit and Welcome bytes.
    /// - Parameters:
    ///   - group: Group which just received a refused or cancelled batch.
    ///   - snapshot: State observed before the batch.
    ///   - candidate: Original tentative candidate observed before the batch.
    /// - Throws: A preparation error when the group lost its candidate and cannot rebuild one.
    private func expectPreserved(_ group: MLSGroup, snapshot: MLSGroupSnapshot, candidate: MLSTentativeCommit) async throws {
        #expect(await group.snapshot() == snapshot)
        let retained = try await group.prepareCommit()
        #expect(retained.commit == candidate.commit)
        #expect(retained.welcome == candidate.welcome)
        #expect(retained.epoch == candidate.epoch)
    }

    /// Rejects a batch whose last proposal exceeds one policy bound. Its first
    /// entry remains admissible on retry and joins the retained proposal in order.
    @Test(arguments: ProposalLimit.allCases)
    func lateCapacityRefusalDoesNotEvict(_ limit: ProposalLimit) async throws {
        let baseline = try fixture()
        let exactBytes = baseline.proposals[0].count + baseline.proposals[1].count
        let policy = try MLSGroupPolicy(
            externalSender: baseline.sender, expectedParticipants: [1, 2, 3, 4],
            maximumProposals: limit == .count ? 2 : 256,
            maximumProposalBytes: limit == .bytes ? exactBytes : 1_048_576,
            maximumMessageBytes: limit == .message ? 4096 : 1_048_576
        )
        let owner = try MLSKeyPackageOwner(userID: 1)
        let group = try await owner.createGroup(groupID: groupID, policy: policy)
        let firstReference = try await group.cacheProposal(baseline.proposals[0])
        let original = try await group.prepareCommit()
        let before = await group.snapshot()

        let last: Data
        if limit == .message {
            last = try MLSProposal.add(baseline.packages[2]).externalMessage(
                groupID: groupID, epoch: 0, signaturePrivateKey: externalKey,
                authenticatedData: Data(count: policy.maximumMessageBytes)
            )
        } else {
            last = baseline.proposals[2]
        }
        let refused = try await group.applyProposalBatch(.append([baseline.proposals[1], last])) { $0.commit }
        if case .applied = refused { Issue.record("Expected refusal at the last entry.") }
        try await expectPreserved(group, snapshot: before, candidate: original)

        let retry = try await group.applyProposalBatch(.append([baseline.proposals[1]])) { $0.commit }
        guard case .applied(let bytes?) = retry, case .commit(let commit) = try MLSPublicMessage.decode(bytes).body else {
            Issue.record("Expected an exact-budget retry to prepare a commit.")
            await group.close()
            return
        }
        let secondReference = try reference(for: baseline.proposals[1])
        #expect(commit.references == [firstReference, secondReference])
        let after = await group.snapshot()
        #expect(after.pendingProposalCount == 2)
        #expect(after.pendingProposalBytes == exactBytes)
        #expect(after.epoch == before.epoch)
        await group.close()
    }

    /// Rolls back staged writes on a bounded or unexpected encoder failure.
    /// An unexpected failure propagates and the original commit stays selectable.
    @Test func encodingRefusalPreservesExactCandidate() async throws {
        let baseline = try fixture()
        let policy = try MLSGroupPolicy(externalSender: baseline.sender, expectedParticipants: [1, 2, 3, 4])
        let owner = try MLSKeyPackageOwner(userID: 1)
        let group = try await owner.createGroup(groupID: groupID, policy: policy)
        _ = try await group.cacheProposal(baseline.proposals[0])
        let original = try await group.prepareCommit()
        let before = await group.snapshot()

        let refused: MLSProposalBatchResult<Data> = try await group.applyProposalBatch(.append([baseline.proposals[1]])) { candidate in
            #expect(candidate.commit != original.commit)
            throw MLSError.capacityExceeded
        }
        if case .applied = refused { Issue.record("Expected refusal from the bounded encoder.") }
        try await expectPreserved(group, snapshot: before, candidate: original)
        await #expect(throws: UnexpectedEncodingFailure.self) {
            let _: MLSProposalBatchResult<Data> = try await group.applyProposalBatch(.append([baseline.proposals[1]])) { _ in
                throw UnexpectedEncodingFailure()
            }
        }
        try await expectPreserved(group, snapshot: before, candidate: original)
        #expect(try await group.acceptCommit(original.commit) == .advanced)
        #expect(await group.snapshot().memberCount == 2)
        await group.close()
    }

    /// Fills the candidate FIFO with accepted batches, then exercises a refused
    /// encode and empty replays while the oldest candidate is still applicable.
    /// - Throws: Synthetic proposal, candidate, or selection failures.
    @Test func refusalAndReplayPreserveOldestApplicableCandidateAtCapacity() async throws {
        let baseline = try fixture()
        let policy = try MLSGroupPolicy(externalSender: baseline.sender, expectedParticipants: [1, 2, 3, 4])
        let owner = try MLSKeyPackageOwner(userID: 1)
        let group = try await owner.createGroup(groupID: groupID, policy: policy)
        let extra = baseline.proposals[1]
        let refusedProposal = baseline.proposals[2]
        let extraReference = try reference(for: extra)
        let refusedReference = try reference(for: refusedProposal)

        /// Publishes a valid fixture batch that leaves a locally committable queue.
        /// - Parameter batch: An append or revoke from the trusted test sender.
        /// - Returns: The successful candidate returned by the batch's encoder.
        /// - Throws: A transaction failure or an unexpected result without a candidate.
        func prepare(_ batch: MLSProposalBatch) async throws -> MLSTentativeCommit {
            let result = try await group.applyProposalBatch(batch) { $0 }
            guard case .applied(let candidate?) = result else { throw MLSError.invalidCommit }
            return candidate
        }

        let earliest = try await prepare(.append([baseline.proposals[0]]))
        _ = try await prepare(.append([extra, refusedProposal]))
        _ = try await prepare(.revoke([refusedReference]))
        var latest = try await prepare(.revoke([extraReference]))
        // Four candidates above and twelve here fill the FIFO while restoring
        // the oldest candidate's proposal set after the final revoke.
        for _ in 0..<6 {
            _ = try await prepare(.append([extra]))
            latest = try await prepare(.revoke([extraReference]))
        }
        let before = await group.snapshot()
        #expect(before.pendingProposalCount == 1)
        #expect(before.hasTentativeCommit)
        #expect(earliest.commit != latest.commit)

        // A propagated encoder error confirms the staged queue can produce a
        // candidate, so the bounded encoder refusal below exercises rollback.
        await #expect(throws: UnexpectedEncodingFailure.self) {
            let _: MLSProposalBatchResult<Data> = try await group.applyProposalBatch(.append([refusedProposal])) { _ in
                throw UnexpectedEncodingFailure()
            }
        }
        let refused: MLSProposalBatchResult<Data> = try await group.applyProposalBatch(.append([refusedProposal])) { _ in
            throw MLSError.capacityExceeded
        }
        guard case .rejected = refused else { throw MLSError.invalidCommit }
        try await expectPreserved(group, snapshot: before, candidate: latest)
        for batch in [MLSProposalBatch.append([]), .revoke([])] {
            let replay = try await prepare(batch)
            #expect(replay.commit == latest.commit)
            #expect(replay.welcome == latest.welcome)
            #expect(replay.epoch == latest.epoch)
        }
        #expect(await group.snapshot() == before)

        #expect(try await group.acceptCommit(earliest.commit) == .advanced)
        let advanced = await group.snapshot()
        #expect(advanced.epoch == 1)
        #expect(advanced.memberCount == 2)
        #expect(advanced.pendingProposalCount == 0)
        #expect(!advanced.hasTentativeCommit)
        await #expect(throws: MLSError.wrongEpoch) { try await group.acceptCommit(earliest.commit) }
        #expect(await group.snapshot() == advanced)
        await group.close()
    }

    /// Rejects wrong group and epoch after a valid entry, then propagates
    /// cancellation raised at the encoder before either proposal or candidate publication.
    @Test func wrongContextAndCancellationPreserveState() async throws {
        let baseline = try fixture()
        let policy = try MLSGroupPolicy(externalSender: baseline.sender, expectedParticipants: [1, 2, 3, 4])
        let owner = try MLSKeyPackageOwner(userID: 1)
        let group = try await owner.createGroup(groupID: groupID, policy: policy)
        _ = try await group.cacheProposal(baseline.proposals[0])
        let original = try await group.prepareCommit()
        let before = await group.snapshot()
        let next = baseline.proposals[1]

        let incorrectContexts: [(Data, UInt64)] = [(Data("other-group".utf8), 0), (groupID, 1)]
        for (proposalGroup, epoch) in incorrectContexts {
            let wrong = try MLSProposal.add(baseline.packages[2]).externalMessage(
                groupID: proposalGroup, epoch: epoch, signaturePrivateKey: externalKey
            )
            let result = try await group.applyProposalBatch(.append([next, wrong])) { $0.commit }
            if case .applied = result { Issue.record("Expected refusal of the wrong proposal context.") }
            try await expectPreserved(group, snapshot: before, candidate: original)
        }

        let cancelled = Task {
            try await group.applyProposalBatch(.append([next])) { candidate in
                withUnsafeCurrentTask { $0?.cancel() }
                return candidate.commit
            }
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        try await expectPreserved(group, snapshot: before, candidate: original)
        await group.close()
    }

    /// Rejects local removal when every member of the current epoch would be
    /// removed, even when the batch includes a newcomer who could later join.
    @Test func selfRemovalRequiresSurvivingCurrentMember() async throws {
        let baseline = try fixture()
        let policy = try MLSGroupPolicy(externalSender: baseline.sender, expectedParticipants: [1, 2, 3, 4])
        let owner = try MLSKeyPackageOwner(userID: 1)
        let group = try await owner.createGroup(groupID: groupID, policy: policy)
        _ = try await group.cacheProposal(baseline.proposals[0])
        let original = try await group.prepareCommit()
        let before = await group.snapshot()
        #expect(before.memberCount == 1)
        let removal = try MLSProposal.remove(0).externalMessage(groupID: groupID, epoch: 0, signaturePrivateKey: externalKey)

        let refused = try await group.applyProposalBatch(.append([removal, baseline.proposals[1]])) { $0.commit }
        guard case .rejected = refused else {
            Issue.record("No current member would remain to commit the removal.")
            await group.close()
            return
        }
        try await expectPreserved(group, snapshot: before, candidate: original)
        #expect(try await group.acceptCommit(original.commit) == .advanced)
        #expect(await group.snapshot().memberCount == 2)
        await group.close()
    }

    /// Stages authenticated self-removal as a distinct outcome without invoking its
    /// encoder. The departing member accepts the surviving peer's selected commit.
    @Test func selfRemovalAwaitsSelectedPeerCommit() async throws {
        let baseline = try fixture()
        let policy = try MLSGroupPolicy(externalSender: baseline.sender, expectedParticipants: [1, 2])
        let survivingOwner = try MLSKeyPackageOwner(userID: 1)
        let departingOwner = try MLSKeyPackageOwner(userID: 2)
        let surviving = try await survivingOwner.createGroup(groupID: groupID, policy: policy)
        let admission = try MLSProposal.add(departingOwner.keyPackage).externalMessage(
            groupID: groupID, epoch: 0, signaturePrivateKey: externalKey
        )
        _ = try await surviving.cacheProposal(admission)
        let initial = try await surviving.prepareCommit()
        let departing = try await departingOwner.join(
            welcome: #require(initial.welcome), expectedGroupID: groupID, policy: policy
        )
        try #require(try await surviving.acceptCommit(initial.commit) == .advanced)

        let empty = try await departing.applyProposalBatch(.append([])) { $0.commit }
        guard case .applied(nil) = empty else {
            Issue.record("An empty queue must produce the ordinary no-candidate result.")
            await departing.close()
            await surviving.close()
            return
        }
        let removal = try MLSProposal.remove(1).externalMessage(groupID: groupID, epoch: 1, signaturePrivateKey: externalKey)
        let staged = try await departing.applyProposalBatch(.append([removal])) { candidate in
            Issue.record("A departing member must not encode its own removal.")
            return candidate.commit
        }
        guard case .awaitingPeerCommit = staged else {
            Issue.record("Self-removal must produce the distinct staged outcome.")
            await departing.close()
            await surviving.close()
            return
        }
        let snapshot = await departing.snapshot()
        #expect(snapshot.epoch == 1)
        #expect(snapshot.memberCount == 2)
        #expect(snapshot.pendingProposalCount == 1)
        #expect(snapshot.pendingProposalBytes == removal.count)
        #expect(!snapshot.hasTentativeCommit)
        #expect(!snapshot.isClosed)

        let survivor = try await surviving.applyProposalBatch(.append([removal])) { $0.commit }
        guard case .applied(let commit?) = survivor else {
            Issue.record("The surviving peer must produce a selectable commit.")
            await departing.close()
            await surviving.close()
            return
        }
        #expect(try await departing.acceptCommit(commit) == .removed)
        #expect(await departing.snapshot().isClosed)
        #expect(try await surviving.acceptCommit(commit) == .advanced)
        #expect(await surviving.snapshot().memberCount == 1)
        await surviving.close()
    }

    /// Rechecks proposals retained across authenticated membership changes.
    /// Revoking a stale proposal can clear the fence for a valid later append.
    @Test func staleQueuedProposalCanBeRevokedBeforeRetry() async throws {
        let baseline = try fixture()
        let policy = try MLSGroupPolicy(externalSender: baseline.sender, expectedParticipants: [1, 2, 3, 4])
        let owner = try MLSKeyPackageOwner(userID: 1)
        let group = try await owner.createGroup(groupID: groupID, policy: policy)
        let staleReference = try await group.cacheProposal(baseline.proposals[0])
        _ = try await group.prepareCommit()
        try await group.setExpectedParticipants([1, 3, 4])
        let before = await group.snapshot()
        #expect(before.pendingProposalCount == 1)
        #expect(before.hasTentativeCommit == false)

        let next = baseline.proposals[1]
        let refused = try await group.applyProposalBatch(.append([next])) { $0.commit }
        if case .applied = refused { Issue.record("Expected the stale retained Add to block the complete batch.") }
        #expect(await group.snapshot() == before)

        let revoked = try await group.applyProposalBatch(.revoke([staleReference])) { $0.commit }
        guard case .applied(nil) = revoked else {
            Issue.record("Expected successful revocation without output.")
            await group.close()
            return
        }
        #expect(await group.snapshot().pendingProposalBytes == 0)
        let retry = try await group.applyProposalBatch(.append([next])) { $0.commit }
        guard case .applied(let bytes?) = retry, case .commit(let commit) = try MLSPublicMessage.decode(bytes).body else {
            Issue.record("Expected the valid retry to prepare a commit.")
            await group.close()
            return
        }
        #expect(commit.references == [try reference(for: next)])
        #expect(await group.snapshot().pendingProposalCount == 1)
        await group.close()
    }
}
