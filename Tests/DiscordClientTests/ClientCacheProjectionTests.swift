// File: Tests/DiscordClientTests/ClientCacheProjectionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCache
import DiscordClient
import DiscordCore
import DiscordGateway
import DiscordHTTP
import DiscordTransport
import DiscordTestSupport
import Foundation
import Testing

/// Tests the optional bridge without coupling the cache product to Gateway or HTTP.
@Suite struct ClientCacheProjectionTests {
    /// A sparse projected channel event and RESUMED cannot extend an older complete name.
    /// - Throws: Unexpected Gateway event, clock, or cache failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func projectedSparseUpdatePreservesOldestFreshness() async throws {
        let clock = ManualClock()
        let cache = try EntityCache(clock: clock)
        let scope = CacheScope(identity: "projection-freshness", intents: 1)
        let foreign = CacheScope(identity: "other", intents: 1)
        let bridge = ClientCacheProjection(cache: cache, scope: scope)
        let shard = try ShardIdentity(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 1)
        let key = EntityKey(kind: .channel, id: 9)
        try await cache.apply(EntitySnapshot(fields: ["name": .string("old")], completeness: .complete),
            for: key, scope: scope)
        try clock.advance(by: .seconds(29))
        try await cache.apply(EntitySnapshot(fields: ["name": .string("foreign")], completeness: .complete),
            for: key, scope: foreign)
        try await bridge.observe(GatewayEvent(shard: shard, name: "CHANNEL_UPDATE", sequence: 1,
            data: .object(["id": .string("9"), "topic": .string("new")]), socketGeneration: 1))
        try await bridge.observe(GatewayEvent(shard: shard, name: "RESUMED", sequence: 2,
            data: .object([:]), socketGeneration: 1))
        #expect(await cache.value(for: key, scope: scope)?.fields["name"] == .string("old"))
        try clock.advance(by: .seconds(2))
        #expect(await cache.value(for: key, scope: scope) == nil)
        #expect(await cache.value(for: key, scope: foreign)?.fields["name"] == .string("foreign"))
        try await cache.apply(EntitySnapshot(fields: ["name": .string("after-expiry")], completeness: .complete),
            for: key, scope: scope)
        try await bridge.observe(GatewayEvent(shard: shard, name: "READY", sequence: 3,
            data: .object([
                "guilds": .array([]), "user": .object(["id": .string("1"), "username": .string("bot")]),
                "session_id": .string("offline"), "resume_gateway_url": .string("wss://offline.invalid"),
            ]), socketGeneration: 2))
        #expect(await cache.value(for: key, scope: scope) == nil)
        #expect(await cache.value(for: key, scope: foreign)?.fields["name"] == .string("foreign"))
    }
    /// A normal raw EOF drains both committed events after a held projection, including its active byte charge.
    /// - Throws: Unexpected queue, publication or bounded fixture failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func orderedTransferDrainsNormalEOF() async throws {
        let shard = try ShardIdentity(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 1)
        let first = try GatewayEvent(shard: shard, name: "FUTURE", sequence: 1, data: .null)
        let second = try GatewayEvent(shard: shard, name: "FUTURE", sequence: 2, data: .null)
        let queue = OrderedProjectionQueue(maximumEvents: 2,
            maximumBytes: first.retainedByteCount + second.retainedByteCount)
        let hub = GatewayEventHub(configuration: try .init())
        let subscription = try await hub.subscribe()
        let entered = TestBarrier(), release = TestBarrier()
        let projection = Task {
            while let item = try await queue.nextCommitted() {
                if item.ordinal == 1 { entered.open(); try await release.wait() }
                try await queue.beginPublication(item.ordinal)
                _ = await hub.publish(item.event.forPublicPublication())
                try await queue.complete(item.ordinal)
            }
        }
        #expect(try await queue.reserve(first) == 1)
        try await queue.commit(1)
        try await entered.wait()
        #expect(try await queue.reserve(second) == 2)
        try await queue.commit(2)
        await #expect(throws: OrderedProjectionFailure.capacityExceeded) { _ = try await queue.reserve(first) }
        #expect(await queue.snapshot().events == 2)
        #expect(await queue.snapshot().bytes == first.retainedByteCount + second.retainedByteCount)
        let byteBound = OrderedProjectionQueue(maximumEvents: 3, maximumBytes: first.retainedByteCount)
        #expect(try await byteBound.reserve(first) == 1)
        await #expect(throws: OrderedProjectionFailure.capacityExceeded) {
            _ = try await byteBound.reserve(second)
        }
        #expect(await byteBound.snapshot().bytes == first.retainedByteCount)
        await byteBound.close()
        #expect(await byteBound.snapshot().bytes == 0)
        await queue.finishInput()
        release.open()
        try await projection.value
        var iterator = subscription.makeAsyncIterator()
        #expect(try await iterator.next()?.sequence == 1)
        #expect(try await iterator.next()?.sequence == 2)
        let drained = await queue.snapshot()
        #expect(drained.events == 0 && drained.bytes == 0)
        #expect(await queue.progress().completed == 2)
        await hub.finish()
        #expect(try await iterator.next() == nil)
        await queue.close()
        #expect(!(await queue.progress()).valid)
    }

    /// Split intake doubles the per-shard reservation while failed resize preserves the original charge.
    /// - Throws: Unexpected budget or shard configuration failure.
    @Test func splitProjectionBudgetIsModeStable() async throws {
        let shard = try GatewayShardConfiguration(maximumBufferedEvents: 2, maximumBufferedBytes: 64)
        let budget = try ClientResourceBudget(maximumClients: 2, maximumShards: 2,
            maximumRawEvents: 4, maximumRawBytes: 128)
        let split = try await budget.reserve(shards: 0, configuration: shard, splitProjection: true)
        try await budget.resize(split, shards: 1, configuration: shard)
        let charged = await budget.snapshot()
        #expect(charged.rawEvents == 4 && charged.rawBytes == 128)
        await #expect(throws: ClientFailure.capacityExceeded) {
            try await budget.resize(split, shards: 2, configuration: shard)
        }
        let unchanged = await budget.snapshot()
        #expect(unchanged.shards == 1 && unchanged.rawEvents == 4)
        await budget.release(split)
        let extreme = try GatewayShardConfiguration(maximumBufferedEvents: Int.max,
            maximumBufferedBytes: Int.max)
        await #expect(throws: ClientFailure.capacityExceeded) {
            _ = try await budget.reserve(shards: 2, configuration: extreme, splitProjection: true)
        }
        #expect(await budget.snapshot().clients == 0)
        let serial = try await budget.reserve(shards: 2, configuration: shard)
        let serialCharge = await budget.snapshot()
        #expect(serialCharge.rawEvents == 4 && serialCharge.rawBytes == 128)
        await budget.release(serial)
        let released = await budget.snapshot()
        #expect(released.rawEvents == 0 && released.rawBytes == 0)
    }

    /// Ordered dispatches project sparse state while control/unknown observations remain raw-only.
    @Test func projectsOnlyEntityDispatches() async throws {
        let cache = try EntityCache(clock: ContinuousClock())
        let scope = CacheScope(identity: "bot-scope", intents: 1)
        let bridge = ClientCacheProjection(cache: cache, scope: scope)
        let shard = try ShardIdentity(botID: UserID(rawValue: 1), topologyGeneration: 0, index: 0, count: 1)
        let key = EntityKey(kind: .channel, id: 9)
        try await bridge.observe(GatewayEvent(shard: shard, name: "CHANNEL_CREATE", sequence: 1,
            data: .object(["id": .string("9"), "name": .string("general")]), socketGeneration: 4))
        let snapshot = try #require(await cache.value(for: key, scope: scope))
        #expect(snapshot.fields["name"] == .string("general"))
        #expect(snapshot.order == CacheObservationOrder(shard: 0, generation: 4, sequence: 1))
        try await bridge.observe(GatewayEvent(shard: shard, name: "CHANNEL_UPDATE", sequence: 2,
            data: .object(["id": .string("9"), "topic": .null]), socketGeneration: 4))
        #expect(await cache.value(for: key, scope: scope)?.fields["name"] == .string("general"))
        #expect(await cache.value(for: key, scope: scope)?.fields["topic"] == .null)
        try await bridge.observe(GatewayEvent(shard: shard, opcode: 99, name: nil, sequence: nil, data: .null))
        try await bridge.observe(GatewayEvent(shard: shard, name: "FUTURE", sequence: 3, data: .null))
        #expect(await cache.statistics().entries == 1)
        #expect(bridge.scope == scope)
        await #expect(throws: EntityCacheFailure.malformedEvent) {
            try await bridge.observe(GatewayEvent(shard: shard, name: "CHANNEL_UPDATE", sequence: 4, data: .null))
        }
        await cache.close()
    }

    /// Service writes conservatively invalidate every intent partition for the credential,
    /// retaining unrelated identities and keeping HTTP response caching independently owned.
    @Test func serviceBridgeInvalidatesAllIdentityPartitions() async throws {
        let clock = ContinuousClock()
        let cache = try EntityCache(clock: clock)
        let scope = CacheScope(identity: "one", intents: 1)
        let alternate = CacheScope(identity: "one", intents: 2)
        let other = CacheScope(identity: "two", intents: 1)
        let key = EntityKey(kind: .user, id: 9)
        for partition in [scope, alternate, other] {
            try await cache.apply(EntitySnapshot(fields: ["id": .string("9")]), for: key, scope: partition)
        }
        let transport = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 204) }])
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: RateLimitCoordinator(clock: clock), clock: clock)
        let services = ClientCacheProjection(cache: cache, scope: scope).services(rest: rest)
        let endpoint = try Endpoint(method: "DELETE", path: ["projected"], authentication: .none,
            successStatuses: [204]) { try EmptyResponse(data: $0) }
        _ = try await services.execute(endpoint)
        #expect(await cache.value(for: key, scope: scope) == nil)
        #expect(await cache.value(for: key, scope: alternate) == nil)
        #expect(await cache.value(for: key, scope: other) != nil)
        #expect(await transport.executionCount == 1)
        await cache.close()
    }
}
