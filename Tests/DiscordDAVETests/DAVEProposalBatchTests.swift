// File: Tests/DiscordDAVETests/DAVEProposalBatchTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Crypto
import DiscordCore
import DiscordModels
import DiscordTransport
import Foundation
import Testing
@testable import DiscordDAVE
@testable import DiscordMLS
@testable import DiscordVoice

/// Exercises proposal transactions through real MLS peers and their supervised Voice adapters.
@Suite struct DAVEProposalBatchTests {
    /// Independent peers and the synthetic delivery authority for their common group.
    private struct Fixture {
        let first: DAVEVoiceSession
        let second: DAVEVoiceSession
        let externalKey: Data
        let firstCredentials: VoiceConnectionCredentials
    }

    /// Rejection cases retain a preexisting proposal and an exact candidate.
    enum Refusal: CaseIterable, Sendable {
        case wrongEpoch, wrongGroup, untrustedSignature, existingDuplicate, withinBatchDuplicate
        case unknownRevocation, repeatedRevocation, duplicateMember, trailingBytes, incompatibleCapabilities
    }

    private let groupID = Data([0, 0, 0, 0, 0, 0, 0, 10])

    /// Encodes a synthetic server frame with a complete integer opcode and data object.
    /// - Parameters:
    ///   - opcode: Documented server JSON opcode.
    ///   - data: Complete synthetic control data.
    /// - Returns: An ordinary Voice frame validated for server direction.
    /// - Throws: Wire construction or Voice framing failures.
    private func json(_ opcode: UInt8, _ data: [String: JSONValue]) throws -> VoiceGatewayFrame {
        let value = try JSONValue.object(["op": .number(JSONNumber(rawValue: String(opcode))),
                                          "d": .object(data)]).serialized()
        return try VoiceGatewayFrame(.text(String(decoding: value, as: UTF8.self)))
    }

    /// Wraps a synthetic server payload in real sequence/opcode framing.
    /// - Parameters:
    ///   - opcode: Binary server opcode.
    ///   - bytes: Opcode payload without the Voice sequence and opcode.
    /// - Returns: Complete parsed Voice frame.
    /// - Throws: Voice framing or size errors.
    private func binary(_ opcode: UInt8, _ bytes: Data) throws -> VoiceGatewayFrame {
        try VoiceGatewayFrame(.binary(Data([0, 1, opcode]) + bytes))
    }

    /// Encodes one append operation with complete signed MLS messages in delivery order.
    /// - Parameter proposals: Signed proposal messages to concatenate.
    /// - Throws: MLS vector or Voice framing errors.
    private func append(_ proposals: [Data]) throws -> VoiceGatewayFrame {
        var bytes = MLSWriter()
        bytes.write(UInt8(0))
        try bytes.writeVector(proposals.reduce(into: Data()) { $0.append($1) })
        return try binary(27, bytes.data)
    }

    /// Encodes one revoke operation with ordered, length-prefixed proposal refs.
    /// - Parameter references: Ordered authenticated proposal references.
    /// - Throws: MLS vector or Voice framing errors.
    private func revoke(_ references: [Data]) throws -> VoiceGatewayFrame {
        var entries = MLSWriter()
        for ref in references { try entries.writeVector(ref) }
        var bytes = MLSWriter()
        bytes.write(UInt8(1))
        try bytes.writeVector(entries.data)
        return try binary(27, bytes.data)
    }

    /// Generates an independent public package and signs an Add with the supplied authority.
    /// - Parameters:
    ///   - userID: Synthetic target participant.
    ///   - epoch: Signing epoch, normally the established epoch one.
    ///   - key: Raw fixture key belonging to the trusted or deliberately untrusted sender.
    /// - Returns: Complete public MLS proposal bytes without private key material.
    /// - Throws: Key generation, signing, or wire encoding errors.
    private func add(_ userID: UInt64, epoch: UInt64 = 1, key: Data) throws -> Data {
        let invitee = try MLSKeyPackageOwner(userID: userID)
        return try MLSProposal.add(invitee.keyPackage)
            .externalMessage(groupID: groupID, epoch: epoch, signaturePrivateKey: key)
    }

    /// Computes the MLS reference of a complete synthetically signed proposal.
    /// - Parameter bytes: The complete public MLS message.
    /// - Throws: MLS decoding or hashing errors.
    private func reference(_ bytes: Data) throws -> Data {
        try MLSCipherSuite2.refHash(label: "MLS 1.0 Proposal Reference",
                                   value: MLSPublicMessage.decode(bytes).authenticatedContent())
    }

    /// Reads the wire candidate using the same self-delimiting MLS envelope as a peer.
    /// - Parameter commands: Outbound response expected to contain only opcode 28.
    /// - Throws: A missing/wrong command or malformed MLS candidate.
    private func candidate(_ commands: [VoiceGatewayFrame]) throws -> MLSTentativeCommit {
        try #require(commands.map(\.opcode) == [28])
        guard case .binary(let bytes) = try #require(commands.first).payload else {
            throw DAVESessionError.invalidMessage
        }
        return try MLSTentativeCommit.decodeDAVECommitWelcome(bytes)
    }

    /// Reads exact commit reference coverage in sender order for fixture assertions.
    /// - Parameter candidate: The wire candidate produced by a live peer.
    /// - Throws: An unparseable candidate or unexpected non-commit body.
    private func references(_ candidate: MLSTentativeCommit) throws -> [Data] {
        guard case .commit(let commit) = try MLSPublicMessage.decode(candidate.commit).body else {
            throw MLSError.invalidCommit
        }
        return commit.references
    }

    /// Sets up a Voice reducer through HELLO, READY, and transport Session Description.
    /// - Parameter credentials: The exact identity of the fixture's adapter.
    /// - Returns: The exact identity's reducer awaiting DAVE authorization.
    /// - Throws: Structural or Voice state transition failures.
    private func waiting(_ credentials: VoiceConnectionCredentials) throws -> VoiceGatewaySessionState {
        var state = try VoiceGatewaySessionState(credentials: credentials, maximumDAVEProtocolVersion: 1)
        let mode = JSONValue.string("aead_xchacha20_poly1305_rtpsize")
        _ = try state.receive(json(8, ["heartbeat_interval": .number(JSONNumber(rawValue: "1000"))]))
        _ = try state.receive(json(2, ["ssrc": .number(JSONNumber(rawValue: "111")), "ip": .string("127.0.0.1"),
            "port": .number(JSONNumber(rawValue: "50000")), "modes": .array([mode])]))
        _ = try state.selectProtocol(address: "127.0.0.1", port: 50000)
        _ = try state.receive(json(4, ["mode": mode, "dave_protocol_version": .number(JSONNumber(rawValue: "1")),
            "secret_key": .array(Array(repeating: .number(JSONNumber(rawValue: "1")), count: 32))]))
        return state
    }

    /// Delivers an exact selected commit or Welcome and checks the ready acknowledgement.
    /// - Parameters:
    ///   - opcode: Selected commit (29) or Welcome (30).
    ///   - bytes: Commit or bare Welcome payload.
    ///   - transition: Exact two-byte server transition ID.
    ///   - peer: Receiving adapter.
    ///   - now: Monotonic synthetic clock value.
    /// - Throws: Voice/MLS framing, transition, or acknowledgement failures.
    private func select(_ opcode: UInt8, _ bytes: Data, transition: UInt16,
                        peer: DAVEVoiceSession, now: TimeInterval) async throws {
        var prefix = MLSWriter()
        prefix.write(transition)
        let commands = try await peer.receive(binary(opcode, prefix.data + bytes), now: now)
        try #require(commands.map(\.opcode) == [23])
    }

    /// Executes an already-selected transition on a real adapter.
    /// - Parameters:
    ///   - transition: The acknowledged transition ID.
    ///   - peer: Recipient that acknowledged the selection.
    ///   - now: Monotonic synthetic clock value.
    /// - Throws: An invalid transition, unexpected response, or other session failure.
    private func execute(_ transition: UInt16, peer: DAVEVoiceSession, now: TimeInterval) async throws {
        let frame = try json(22, ["transition_id": .number(JSONNumber(rawValue: String(transition)))])
        let commands = try await peer.receive(frame, now: now)
        try #require(commands.isEmpty)
    }

    /// Produces two ready peers and guarantees both adapters are closed after the test.
    /// - Parameter body: Scenario to run with the negotiated, bound peers.
    /// - Throws: Configuration, negotiation, crypto, or scenario errors.
    private func withEstablishedPeers(_ body: (Fixture) async throws -> Void) async throws {
        let external = P256.Signing.PrivateKey(compactRepresentable: false)
        let sender = try MLSExternalSender(signatureKey: external.publicKey.x963Representation,
                                           credential: MLSCredential(identity: Data("batch-fixture".utf8)))
        let firstCredentials = VoiceConnectionCredentials(guildID: GuildID(rawValue: 1),
            userID: UserID(rawValue: 1), channelID: ChannelID(rawValue: 10), sessionID: "batch-1",
            token: "synthetic", endpoint: "voice.discord.media", generation: 1)
        let secondCredentials = VoiceConnectionCredentials(guildID: GuildID(rawValue: 1),
            userID: UserID(rawValue: 2), channelID: ChannelID(rawValue: 10), sessionID: "batch-2",
            token: "synthetic", endpoint: "voice.discord.media", generation: 1)
        let first = try DAVEVoiceSession(identity: firstCredentials.identity, groupID: groupID,
            signaturePrivateKey: P256.Signing.PrivateKey(compactRepresentable: false).rawRepresentation,
            externalSender: sender, now: { 2 })
        let second = try DAVEVoiceSession(identity: secondCredentials.identity, groupID: groupID,
            signaturePrivateKey: P256.Signing.PrivateKey(compactRepresentable: false).rawRepresentation,
            externalSender: sender, now: { 2 })
        do {
            _ = try await first.start(protocolVersion: 1)
            let secondPackage = try await second.start(protocolVersion: 1)
            guard case .binary(let bytes) = try #require(secondPackage.first).payload else {
                throw DAVESessionError.invalidMessage
            }
            let package = try MLSKeyPackage.decode(bytes, messageWrapped: false)
            let connect = try json(11, ["user_ids": .array(["1", "2", "3", "4", "5"].map(JSONValue.string))])
            let senderFrame = try binary(25, sender.encoded())
            for peer in [first, second] {
                _ = try await peer.receive(connect, now: 0)
                _ = try await peer.receive(senderFrame, now: 0)
            }
            let addSecond = try MLSProposal.add(package)
                .externalMessage(groupID: groupID, epoch: 0, signaturePrivateKey: external.rawRepresentation)
            let initial = try await candidate(first.receive(append([addSecond]), now: 1))
            let welcome = try #require(initial.welcome)
            try await select(29, initial.commit, transition: 7, peer: first, now: 1)
            try await select(30, Data(welcome.dropFirst(4)), transition: 7, peer: second, now: 1)
            for peer in [first, second] {
                try await execute(7, peer: peer, now: 1)
                try await peer.bindSSRC(111, userID: UserID(rawValue: 1))
                try await peer.bindSSRC(222, userID: UserID(rawValue: 2))
            }
            try await body(Fixture(first: first, second: second, externalKey: external.rawRepresentation,
                                   firstCredentials: firstCredentials))
        } catch {
            await first.close()
            await second.close()
            throw error
        }
        await first.close()
        await second.close()
        #expect(await first.snapshot().isClosed)
        #expect(await second.snapshot().isClosed)
    }

    /// Replaces MLS 1.0 in an otherwise well-formed Add's KeyPackage capabilities.
    /// - Parameter proposal: A synthetic external MLSMessage containing a suite-2 Add.
    /// - Returns: The proposal with the single advertised version changed to two.
    /// - Throws: Wire or fixture assertion failures if the expected structure moved.
    private func withIncompatibleCapabilities(_ proposal: Data) throws -> Data {
        var reader = try MLSReader(proposal)
        try #require(reader.readUInt16() == 1) // MLSMessage version.
        try #require(reader.readUInt16() == 1) // Public message format.
        _ = try reader.readVector() // Group ID.
        _ = try reader.readUInt64() // Epoch.
        try #require(reader.readUInt8() == 2) // External sender.
        _ = try reader.readUInt32() // Sender index.
        _ = try reader.readVector() // Authenticated data.
        try #require(reader.readUInt8() == 2) // Proposal content.
        try #require(reader.readUInt16() == 1) // Add proposal.
        try #require(reader.readUInt16() == 1) // KeyPackage version.
        try #require(reader.readUInt16() == 2) // KeyPackage cipher suite.
        _ = try reader.readVector() // Init key.
        _ = try reader.readVector() // Leaf encryption key.
        _ = try reader.readVector() // Leaf signature key.
        try #require(reader.readUInt16() == 1) // Basic credential.
        _ = try reader.readVector() // Credential identity.
        try #require(reader.readVector() == Data([0, 1])) // Only MLS 1.0 is advertised.
        var incompatible = proposal
        incompatible[incompatible.startIndex + proposal.count - reader.remainingCount - 1] = 2
        #expect(throws: MLSError.invalidConfiguration) { try MLSPublicMessage.decode(incompatible) }
        return incompatible
    }

    /// Uses a batch with an otherwise-valid prefix where possible, so a no-output result
    /// alone cannot disguise partial insertion or removal.
    /// - Parameters:
    ///   - refusal: Batch failure mode.
    ///   - queued: Proposal already installed in the current queue.
    ///   - next: Distinct valid proposal available to place ahead of a rejected entry.
    ///   - key: Synthetic signing authority trusted by the fixture.
    /// - Throws: Synthetic key generation or frame encoding failures.
    private func rejectedFrame(_ refusal: Refusal, queued: Data, next: Data, key: Data) throws -> VoiceGatewayFrame {
        switch refusal {
        case .wrongEpoch:
            try append([next, add(5, epoch: 0, key: key)])
        case .wrongGroup:
            try append([next, MLSProposal.add(MLSKeyPackageOwner(userID: 5).keyPackage)
                .externalMessage(groupID: Data([11]), epoch: 1, signaturePrivateKey: key)])
        case .untrustedSignature:
            try append([next, add(5, key: P256.Signing.PrivateKey(compactRepresentable: false).rawRepresentation)])
        case .existingDuplicate:
            try append([next, queued])
        case .withinBatchDuplicate:
            try append([next, next])
        case .unknownRevocation:
            try revoke([reference(queued), Data(repeating: 0, count: 32)])
        case .repeatedRevocation:
            try revoke([reference(queued), reference(queued)])
        case .duplicateMember:
            try append([next, add(4, key: key)])
        case .trailingBytes:
            try binary(27, Data([0, 0, 0]))
        case .incompatibleCapabilities:
            try append([next, withIncompatibleCapabilities(add(5, key: key))])
        }
    }

    /// Rejection restores Voice readiness, preserves media, and permits original commit selection.
    /// - Parameter refusal: Batch failure to inject after staging a real candidate.
    /// - Throws: Unexpected signaling, authorization, candidate, or crypto failures.
    @Test(arguments: Refusal.allCases)
    func rejectedBatchPreservesEpochQueueAndExactCandidate(_ refusal: Refusal) async throws {
        try await withEstablishedPeers { fixture in
            let queued = try add(3, key: fixture.externalKey)
            let next = try add(4, key: fixture.externalKey)
            let originalCommands = try await fixture.first.receive(append([queued]), now: 2)
            let original = try candidate(originalCommands)
            _ = try await fixture.second.receive(append([queued]), now: 2)
            #expect(original.epoch == 2)
            #expect(try references(original) == [reference(queued)])

            var voice = try await fixture.first.authorizeGateway(waiting(fixture.firstCredentials))
            let rejection = try rejectedFrame(refusal, queued: queued, next: next, key: fixture.externalKey)
            guard case .processE2EE(let admitted) = try voice.receive(rejection) else {
                throw DAVESessionError.invalidMessage
            }
            #expect(voice.phase == .awaitingE2EE)
            let commands = try await fixture.first.receive(admitted, now: 2)
            #expect(commands.isEmpty)
            voice = try await fixture.first.authorizeGateway(voice)
            #expect(voice.phase == .ready)
            let opus = Data([0xF8, 1, 2, 3])
            let outbound = try await fixture.first.seal(opus, ssrc: 111)
            #expect(try await fixture.second.open(outbound, ssrc: 111) == opus)
            let reverse = try await fixture.second.seal(opus, ssrc: 222)
            #expect(try await fixture.first.open(reverse, ssrc: 222) == opus)

            #expect(try await fixture.first.receive(append([]), now: 2) == originalCommands)
            #expect(try await fixture.first.receive(revoke([]), now: 2) == originalCommands)
            try await select(29, original.commit, transition: 8, peer: fixture.first, now: 2)
            try await select(29, original.commit, transition: 8, peer: fixture.second, now: 2)
            try await execute(8, peer: fixture.first, now: 2)
            try await execute(8, peer: fixture.second, now: 2)
            let advanced = try await fixture.first.seal(opus, ssrc: 111)
            #expect(try await fixture.second.open(advanced, ssrc: 111) == opus)
        }
    }

    /// A valid retry publishes every entry in order. Revoking the full queue consumes it.
    /// - Throws: Unexpected signaling, candidate, or MLS failures.
    @Test func validRetryAndRevokeToEmptyPublishWholeBatch() async throws {
        try await withEstablishedPeers { fixture in
            let third = try add(3, key: fixture.externalKey)
            let fourth = try add(4, key: fixture.externalKey)
            let thirdRef = try reference(third)
            let fourthRef = try reference(fourth)
            #expect(try await fixture.first.receive(append([]), now: 2).isEmpty)
            #expect(try await fixture.first.receive(revoke([]), now: 2).isEmpty)
            #expect(try await fixture.first.receive(append([third, fourth, third]), now: 2).isEmpty)
            let retry = try await candidate(fixture.first.receive(append([third, fourth]), now: 2))
            #expect(try references(retry) == [thirdRef, fourthRef])
            #expect(try await fixture.first.receive(revoke([thirdRef, fourthRef]), now: 2).isEmpty)
            #expect(try await fixture.first.receive(append([]), now: 2).isEmpty)
            #expect(try await fixture.first.receive(revoke([thirdRef]), now: 2).isEmpty)
            let afterEmpty = try await candidate(fixture.first.receive(append([fourth]), now: 2))
            #expect(try references(afterEmpty) == [fourthRef])
        }
    }

    /// Partial revocation replaces the tentative commit on each established peer.
    /// Both peers select the same replacement and can exchange media after Execute.
    @Test func partialMultiRevokeReplacesCandidateAndSelectsSurvivor() async throws {
        try await withEstablishedPeers { fixture in
            let third = try add(3, key: fixture.externalKey)
            let fourth = try add(4, key: fixture.externalKey)
            let fifth = try add(5, key: fixture.externalKey)
            let thirdRef = try reference(third)
            let fourthRef = try reference(fourth)
            let fifthRef = try reference(fifth)

            let additions = try append([third, fourth, fifth])
            let original = try await candidate(fixture.first.receive(additions, now: 2))
            #expect(try references(original) == [thirdRef, fourthRef, fifthRef])
            _ = try await fixture.second.receive(additions, now: 2)

            let revocations = try revoke([fourthRef, thirdRef])
            let replacement = try await candidate(fixture.first.receive(revocations, now: 2))
            let peerCandidate = try await candidate(fixture.second.receive(revocations, now: 2))
            #expect(replacement.commit != original.commit)
            #expect(try references(replacement) == [fifthRef])
            #expect(try references(peerCandidate) == [fifthRef])

            for peer in [fixture.first, fixture.second] {
                try await select(29, replacement.commit, transition: 8, peer: peer, now: 2)
                try await execute(8, peer: peer, now: 2)
            }
            let opus = Data([0xF8, 1, 2, 3])
            let sealed = try await fixture.first.seal(opus, ssrc: 111)
            #expect(try await fixture.second.open(sealed, ssrc: 111) == opus)
        }
    }

    /// A member fence invalidates a queued Add, and a refused batch preserves that queue
    /// so it can be revalidated or revoked after the authenticated membership changes.
    /// - Throws: Unexpected signaling, candidate, or MLS failures.
    @Test func staleQueuedProposalRecheckPreservesQueue() async throws {
        try await withEstablishedPeers { fixture in
            let third = try add(3, key: fixture.externalKey)
            let fourth = try add(4, key: fixture.externalKey)
            let thirdRef = try reference(third)
            let original = try await candidate(fixture.first.receive(append([third]), now: 2))
            #expect(try references(original) == [thirdRef])

            let disconnected = try json(13, ["user_id": .string("3")])
            #expect(try await fixture.first.receive(disconnected, now: 2).isEmpty)
            #expect(try await fixture.first.receive(append([fourth]), now: 2).isEmpty)

            let reconnected = try json(11, ["user_ids": .array([.string("3")])])
            #expect(try await fixture.first.receive(reconnected, now: 2).isEmpty)
            let revalidated = try await candidate(fixture.first.receive(append([]), now: 2))
            #expect(try references(revalidated) == [thirdRef])

            #expect(try await fixture.first.receive(disconnected, now: 2).isEmpty)
            #expect(try await fixture.first.receive(revoke([thirdRef]), now: 2).isEmpty)
            let retried = try await candidate(fixture.first.receive(append([fourth]), now: 2))
            #expect(try references(retried) == [reference(fourth)])
        }
    }
}
