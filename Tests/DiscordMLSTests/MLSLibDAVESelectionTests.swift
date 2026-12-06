// File: Tests/DiscordMLSTests/MLSLibDAVESelectionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

#if os(macOS) || os(Linux)
import Crypto
import Dispatch
import Foundation
import Testing
@testable import DiscordMLS

/// Exercises established-epoch selection against the opt-in pinned libdave session peer.
/// Independent child processes hold their private keys and exchange only synthetic wire
/// fixtures and transient epoch authenticators over anonymous pipes.
@Suite struct MLSLibDAVESelectionTests {
    /// Each choice runs a fresh transcript with its own package and group state.
    enum Selection: String, CaseIterable, Sendable { case earlier, latest }

    /// Runs an earlier or latest local selection from an identical applicable proposal set
    /// after an intervening Add and revoke. An established native peer validates the Commit
    /// and a fresh native invitee independently joins the paired Welcome.
    /// - Parameter selection: Which applicable candidate's exact Commit and Welcome to select.
    /// - Throws: Synthetic MLS setup, child protocol, authentication or experiment failure.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["DISCORDKIT_LIBDAVE_SESSION_ORACLE"] != nil),
          arguments: Selection.allCases)
    func selectsEitherApplicableCandidate(_ selection: Selection) async throws {
        let executable = try #require(ProcessInfo.processInfo.environment["DISCORDKIT_LIBDAVE_SESSION_ORACLE"])
        let bob = try LibDAVEPeer(executable: executable)
        defer { bob.close() }
        let carol = try LibDAVEPeer(executable: executable)
        defer { carol.close() }

        let external = P256.Signing.PrivateKey(compactRepresentable: false)
        let sender = try MLSExternalSender(signatureKey: external.publicKey.x963Representation,
            credential: MLSCredential(identity: Data("synthetic-gateway".utf8)))
        let groupID = Data([0, 0, 0, 0, 0, 0, 0, 4])
        let policy = try MLSGroupPolicy(externalSender: sender, expectedParticipants: [1, 2, 3, 4])
        let bobPackage = try bob.open(groupID: groupID, sender: sender, userID: 2)
        let carolPackage = try carol.open(groupID: groupID, sender: sender, userID: 3)
        let alice = try MLSKeyPackageOwner(userID: 1)
        let otherInvitee = try MLSKeyPackageOwner(userID: 4)
        let group = try await alice.createGroup(groupID: groupID, policy: policy)

        let addBob = try MLSProposal.add(bobPackage).externalMessage(groupID: groupID, epoch: 0,
            signaturePrivateKey: external.rawRepresentation)
        _ = try await group.cacheProposal(addBob)
        let initial = try await group.prepareCommit()
        try #require(try await group.acceptCommit(initial.commit) == .advanced)
        try bob.join(welcome: #require(initial.welcome))
        try await requireAgreement(group, peer: bob, epoch: 1, roster: [1, 2])

        let addCarol = try MLSProposal.add(carolPackage).externalMessage(groupID: groupID, epoch: 1,
            signaturePrivateKey: external.rawRepresentation)
        _ = try await group.cacheProposal(addCarol)
        try bob.append(proposal: addCarol)
        let earlier = try await group.prepareCommit()

        let addOther = try MLSProposal.add(otherInvitee.keyPackage).externalMessage(groupID: groupID, epoch: 1,
            signaturePrivateKey: external.rawRepresentation)
        let removedReference = try await group.cacheProposal(addOther)
        try bob.append(proposal: addOther)
        let obsolete = try await group.prepareCommit()

        try await group.revokeProposal(removedReference)
        try bob.revoke(reference: removedReference)
        let latest = try await group.prepareCommit()
        let distinctCandidates = earlier.commit != latest.commit && earlier.commit != obsolete.commit
            && latest.commit != obsolete.commit
        try #require(distinctCandidates)
        let sameCandidateEpoch = earlier.epoch == 2 && latest.epoch == 2
        try #require(sameCandidateEpoch)
        let earlierWelcome = try #require(earlier.welcome)
        let latestWelcome = try #require(latest.welcome)
        let distinctWelcomes = earlierWelcome != latestWelcome
        try #require(distinctWelcomes)

        let nativeObsolete = try bob.accept(commit: obsolete.commit)
        try #require(nativeObsolete == .invalid)
        await #expect(throws: MLSError.invalidCommit) { try await group.acceptCommit(obsolete.commit) }
        try await requireAgreement(group, peer: bob, epoch: 1, roster: [1, 2])

        let winner = selection == .earlier ? earlier : latest
        let sibling = selection == .earlier ? latest : earlier
        let pairedWelcome = selection == .earlier ? earlierWelcome : latestWelcome
        let nativeSelected = try bob.accept(commit: winner.commit)
        try #require(nativeSelected == .accepted)
        try carol.join(welcome: pairedWelcome)
        try #require(try await group.acceptCommit(winner.commit) == .advanced)
        try await requireAgreement(group, peer: bob, epoch: 2, roster: [1, 2, 3])
        try await requireAgreement(group, peer: carol, epoch: 2, roster: [1, 2, 3])

        await #expect(throws: MLSError.wrongEpoch) { try await group.acceptCommit(winner.commit) }
        await #expect(throws: MLSError.wrongEpoch) { try await group.acceptCommit(sibling.commit) }
        try await requireAgreement(group, peer: bob, epoch: 2, roster: [1, 2, 3])
        #expect(await group.snapshot().hasTentativeCommit == false)

        await group.close()
        await otherInvitee.close()
        try carol.finish()
        try bob.finish()
    }

    /// Compares one Swift epoch with libdave's independently validated session state.
    /// libdave exposes the roster and epoch authenticator through its session interface.
    /// Only the boolean authenticator comparison enters assertion diagnostics.
    /// - Parameters:
    ///   - group: Swift owner expected to agree with the accepted native state.
    ///   - peer: Independent native session that accepted the Commit or Welcome.
    ///   - epoch: Exact Swift epoch after the relevant delivery-service selection.
    ///   - roster: Sorted synthetic IDs expected at both owners.
    /// - Throws: Session, state or consistency failures.
    private func requireAgreement(_ group: MLSGroup, peer: LibDAVEPeer, epoch: UInt64,
                                  roster: [UInt64]) async throws {
        let native = try peer.state()
        let swiftRoster = try await group.memberIdentities().keys.sorted()
        #expect(swiftRoster == roster)
        #expect(native.roster == roster)
        #expect(await group.snapshot().epoch == epoch)
        let authenticatorsMatch = try await group.epochAuthenticator() == native.authenticator
        try #require(authenticatorsMatch)
    }

    /// Owns a single synthetic native session child, bounded command pipes and watchdog.
    private final class LibDAVEPeer {
        /// The fixture commands at the anonymous pipe boundary.
        private enum Command: String, Sendable {
            case open = "OPEN", join = "JOIN", add = "ADD", revoke = "REVOKE"
            case accept = "ACCEPT", state = "STATE", quit = "QUIT"
        }

        /// Fixed return codes expose protocol failures without including raw wire data.
        private enum ProtocolError: Error {
            case invalidReply(Command)
            case malformedHex
            case unhealthyExit
        }

        /// The native session's destination-independent selection outcomes.
        enum Outcome: String {
            case accepted = "OK", invalid = "INVALID", ignored = "IGNORED"
        }

        private static let maximumLineBytes = 65_536
        private let process: Process
        private let input: FileHandle
        private let output: FileHandle
        private let watchdog: DispatchWorkItem

        /// Launches one child with private pipes and an independent shutdown deadline.
        /// - Parameter executable: Explicit locally built libdave oracle executable.
        /// - Throws: OS process-launch errors without requiring a remote connection.
        init(executable: String) throws {
            let process = Process(), stdin = Pipe(), stdout = Pipe()
            process.executableURL = URL(fileURLWithPath: executable)
            process.environment = [:]
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = FileHandle.nullDevice
            let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
            self.process = process
            input = stdin.fileHandleForWriting
            output = stdout.fileHandleForReading
            self.watchdog = watchdog
            try process.run()
            DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: watchdog)
        }

        /// Closes communication, terminates an unfinished child and joins it on every path.
        func close() {
            try? input.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            watchdog.cancel()
            try? output.close()
        }

        /// Initializes the native session with one synthetic identity and external sender.
        /// - Parameters:
        ///   - groupID: Big-endian Voice channel identifier used as the MLS group ID.
        ///   - sender: Synthetic trusted external sender whose private key stays in Swift.
        ///   - userID: Authorized fixed fixture identity for the independent native peer.
        /// - Returns: The native peer's newly generated, bare public KeyPackage decoded by Swift.
        /// - Throws: Native initialization, pipe, framing or package validation errors.
        func open(groupID: Data, sender: MLSExternalSender, userID: UInt64) throws -> MLSKeyPackage {
            let response = try exchange(.open, [hex(groupID), hex(try sender.encoded()), String(userID)])
            guard response.count == 2, response[0] == "PACKAGE" else { throw ProtocolError.invalidReply(.open) }
            let package = try MLSKeyPackage.decode(unhex(response[1]))
            try package.validate(now: 0, validateLifetime: false)
            return package
        }

        /// Sends the bare Welcome used at libdave's session boundary and expects successful join.
        /// - Parameter welcome: Complete, wrapped MLS Welcome emitted by the Swift candidate.
        /// - Throws: Pipe or native Welcome validation errors.
        func join(welcome: Data) throws {
            try expectOK(.join, [hex(welcome.dropFirst(4))])
        }

        /// Delivers one trusted proposal in the native append vector.
        /// - Parameter proposal: Complete signed MLS public message.
        /// - Throws: Vector serialization, pipe or native admission errors.
        func append(proposal: Data) throws {
            var batch = MLSWriter()
            try batch.writeVector(proposal)
            try expectOK(.add, [hex(batch.data)])
        }

        /// Delivers one authenticated revocation instruction in the native reference vector.
        /// - Parameter reference: Exact hash of the proposal being revoked.
        /// - Throws: Vector serialization, pipe or native revocation errors.
        func revoke(reference: Data) throws {
            var references = MLSWriter()
            try references.writeVector(reference)
            var batch = MLSWriter()
            try batch.writeVector(references.data)
            try expectOK(.revoke, [hex(batch.data)])
        }

        /// Delivers the selected wire Commit to libdave without reconstructing any bytes.
        /// - Parameter commit: Complete versioned MLS public Commit, including its membership tag.
        /// - Returns: The native session's explicit commit-processing outcome.
        /// - Throws: Incomplete or unknown pipe responses.
        func accept(commit: Data) throws -> Outcome {
            let response = try exchange(.accept, [hex(commit)])
            guard response.count == 1, let result = Outcome(rawValue: String(response[0])) else {
                throw ProtocolError.invalidReply(.accept)
            }
            return result
        }

        /// Reads the native session's authenticated roster and transient authenticator.
        /// - Returns: Ordered synthetic IDs and exactly 32 secret bytes held only in test memory.
        /// - Throws: Pipe errors or unexpected response framing, with no payload in diagnostics.
        func state() throws -> (roster: [UInt64], authenticator: Data) {
            let response = try exchange(.state)
            guard response.count == 3, response[0] == "STATE" else { throw ProtocolError.invalidReply(.state) }
            let authenticator = try unhex(response[1])
            let identities = response[2].split(separator: ",", omittingEmptySubsequences: false)
            let roster = identities.compactMap { UInt64($0) }
            guard authenticator.count == 32, !roster.isEmpty, roster.count == identities.count else {
                throw ProtocolError.invalidReply(.state)
            }
            return (roster, authenticator)
        }

        /// Requests cooperative shutdown and verifies the child completed the transcript.
        /// - Throws: A missing acknowledgement or nonzero process status.
        func finish() throws {
            try expectOK(.quit)
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw ProtocolError.unhealthyExit }
        }

        /// Requires an acknowledgement from a fixture command with no extra response fields.
        /// - Parameters:
        ///   - command: Native operation expected to succeed.
        ///   - fields: Encoded synthetic arguments, excluding the opcode.
        /// - Throws: Pipe errors or a fixed unexpected-reply error.
        private func expectOK(_ command: Command, _ fields: [String] = []) throws {
            guard try exchange(command, fields) == ["OK"] else { throw ProtocolError.invalidReply(command) }
        }

        /// Exchanges one bounded ASCII pipe line and splits a reply into its protocol fields.
        /// - Parameters:
        ///   - command: Fixed native operation.
        ///   - fields: Optional synthetic arguments, encoded without spaces or line breaks.
        /// - Returns: One response delimited by single spaces.
        /// - Throws: I/O errors, EOF, malformed UTF-8 or an overlong command or response.
        private func exchange(_ command: Command, _ fields: [String] = []) throws -> [Substring] {
            let request = ([command.rawValue] + fields).joined(separator: " ") + "\n"
            guard request.utf8.count <= Self.maximumLineBytes else { throw MLSError.capacityExceeded }
            try input.write(contentsOf: Data(request.utf8))
            var bytes = Data()
            while bytes.count < Self.maximumLineBytes {
                guard let next = try output.read(upToCount: 1), let byte = next.first else {
                    throw ProtocolError.invalidReply(command)
                }
                if byte == 10 {
                    guard let line = String(data: bytes, encoding: .utf8) else { throw ProtocolError.invalidReply(command) }
                    return line.split(separator: " ", omittingEmptySubsequences: false)
                }
                bytes.append(byte)
            }
            throw MLSError.capacityExceeded
        }

        /// Encodes bytes into lowercase hexadecimal for one native protocol field.
        /// - Parameter bytes: Synthetic public payload passed through the anonymous pipe.
        /// - Returns: Exactly two lowercase ASCII characters per byte.
        private func hex(_ bytes: Data) -> String {
            bytes.map { String(format: "%02x", $0) }.joined()
        }

        /// Decodes one strictly lowercase hexadecimal field without disclosing its contents.
        /// - Parameter field: Untrusted bounded text emitted by the native child.
        /// - Returns: One decoded byte per pair of ASCII characters.
        /// - Throws: Odd length or a character outside ASCII 0–9 and a–f.
        private func unhex(_ field: Substring) throws -> Data {
            let source = Array(field.utf8)
            guard source.count.isMultiple(of: 2) else { throw ProtocolError.malformedHex }
            var bytes = Data()
            for offset in stride(from: 0, to: source.count, by: 2) {
                let pair = source[offset..<offset + 2]
                guard pair.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                      let value = UInt8(String(decoding: pair, as: UTF8.self), radix: 16) else {
                    throw ProtocolError.malformedHex
                }
                bytes.append(value)
            }
            return bytes
        }
    }
}
#endif
