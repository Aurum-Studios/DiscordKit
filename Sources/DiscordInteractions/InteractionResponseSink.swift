// File: Sources/DiscordInteractions/InteractionResponseSink.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordHTTP
import DiscordModels
import Foundation

/// One trusted receipt observation expressed in a monotonic transport clock domain.
/// Both cutoffs must come from the same age sample; queued work cannot grant a new window.
package struct InteractionDeadlines<I: InstantProtocol>: Sendable where I.Duration == Duration {
    /// Exclusive initial-response cutoff.
    package let initial: I
    /// Exclusive continuation-token cutoff.
    package let token: I

    /// Retains the two absolute cutoffs without reading the clock or starting work.
    /// - Parameters:
    ///   - initial: Socket receipt plus three seconds.
    ///   - token: The same receipt plus 900 seconds.
    package init(initial: I, token: I) { self.initial = initial; self.token = token }
}

/// Injected response mechanics for one exact interaction. Initial HTTP delivery may publish an inline 200
/// response; Gateway delivery must call the HTTP callback endpoint. Continuations always use HTTP REST.
/// Closures receive remaining monotonic timeout, must cooperate with cancellation, and must not retry an
/// ambiguous initial submission. Construction starts no work and owns no shared transport/client lifetime.
public struct InteractionResponseSink: Sendable {
    /// Carries the exact validated bytes charged to acknowledgement admission into built-in delivery.
    /// Custom typed callbacks retain their existing response input and ignore this internal byte value.
    let initial: @Sendable (InteractionResponse, InteractionType, Data, Duration, HTTPSubmissionEvidence?) async throws -> Void
    /// Each initial claim receives its own evidence; custom sinks provide none and remain conservative.
    let initialSubmissionEvidence: (@Sendable () -> HTTPSubmissionEvidence)?
    let edit: @Sendable (InteractionMessageEdit, Duration) async throws -> Message
    let followup: @Sendable (InteractionMessageCreate, Duration) async throws -> Message
    let delete: @Sendable (Duration) async throws -> Void

    /// Binds transport mechanics without starting tasks, opening connections or acknowledging input.
    /// - Parameters:
    ///   - initial: Dedicated initial callback path; successful return confirms adapter acceptance.
    ///     Throw `InteractionDeliveryError.notSubmitted` only with positive evidence that no bytes were submitted.
    ///   - editOriginal: Original-response PATCH; nil reports missing configuration before network I/O.
    ///   - followup: Follow-up POST; nil reports missing configuration before network I/O.
    ///   - deleteOriginal: Original-response DELETE; nil reports missing configuration before network I/O.
    ///     Timeout arguments are positive remaining durations, with a maximum fifteen-minute token lifetime.
    public init(initial: @escaping @Sendable (InteractionResponse, Duration) async throws -> Void,
        editOriginal: (@Sendable (InteractionMessageEdit, Duration) async throws -> Message)? = nil,
        followup: (@Sendable (InteractionMessageCreate, Duration) async throws -> Message)? = nil,
        deleteOriginal: (@Sendable (Duration) async throws -> Void)? = nil) {
        self.initial = { response, _, _, timeout, _ in try await initial(response, timeout) }
        initialSubmissionEvidence = nil
        self.edit = editOriginal ?? { _, _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
        self.followup = followup ?? { _, _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
        self.delete = deleteOriginal ?? { _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
    }

    /// Binds package-owned delivery to the responder's complete validated callback serialization.
    /// - Parameters:
    ///   - encodedInitial: Receives exactly the bytes charged to admission and the remaining deadline.
    ///     This closure must preserve ambiguous-submission semantics and must not encode the callback again.
    ///   - interactionType: Optional sink-bound trigger kind. A mismatched response owner retains the old
    ///     typed compatibility validation against this kind, without another serialization. Nil adds no binding.
    ///   - initialSubmissionEvidence: Optional evidence shared with a package-owned one-shot REST callback.
    ///     Supply only the same evidence object used by the transport for this initial response.
    ///   - editOriginal: Optional typed original edit, retaining the public initializer's failure behavior.
    ///   - followup: Optional typed follow-up, retaining independent continuation ownership.
    ///   - deleteOriginal: Optional typed deletion, retaining independent continuation ownership.
    /// Construction starts no work. Only the responder supplies bytes, after trigger and payload validation;
    /// no public raw-byte callback path bypasses those checks.
    package init(encodedInitial: @escaping @Sendable (Data, Duration) async throws -> Void,
        interactionType: InteractionType? = nil,
        initialSubmissionEvidence: HTTPSubmissionEvidence? = nil,
        editOriginal: (@Sendable (InteractionMessageEdit, Duration) async throws -> Message)? = nil,
        followup: (@Sendable (InteractionMessageCreate, Duration) async throws -> Message)? = nil,
        deleteOriginal: (@Sendable (Duration) async throws -> Void)? = nil) {
        initial = { response, validatedType, bytes, timeout, _ in
            if let interactionType, interactionType != validatedType {
                _ = try response.jsonValue(interactionType: interactionType)
            }
            try await encodedInitial(bytes, timeout)
        }
        if let initialSubmissionEvidence {
            self.initialSubmissionEvidence = { initialSubmissionEvidence }
        } else {
            self.initialSubmissionEvidence = nil
        }
        edit = editOriginal ?? { _, _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
        self.followup = followup ?? { _, _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
        delete = deleteOriginal ?? { _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
    }

    /// Binds package-owned callback delivery to a fresh proof object for each responder claim.
    /// - Parameters:
    ///   - encodedInitialWithEvidence: Sends the responder's validated bytes with this claim's evidence.
    ///   - interactionType: Optional bound trigger kind checked before delivery.
    ///   - editOriginal: Optional original edit, including its own entity invalidation owner.
    ///   - followup: Optional follow-up sender.
    ///   - deleteOriginal: Optional original deletion sender.
    /// No transport operation begins during construction.
    package init(encodedInitialWithEvidence: @escaping @Sendable (Data, Duration, HTTPSubmissionEvidence) async throws -> Void,
        interactionType: InteractionType? = nil,
        editOriginal: (@Sendable (InteractionMessageEdit, Duration) async throws -> Message)? = nil,
        followup: (@Sendable (InteractionMessageCreate, Duration) async throws -> Message)? = nil,
        deleteOriginal: (@Sendable (Duration) async throws -> Void)? = nil) {
        initial = { response, validatedType, bytes, timeout, evidence in
            if let interactionType, interactionType != validatedType {
                _ = try response.jsonValue(interactionType: interactionType)
            }
            guard let evidence else { throw DiscordError.validation(.invalidValue) }
            try await encodedInitialWithEvidence(bytes, timeout, evidence)
        }
        initialSubmissionEvidence = { HTTPSubmissionEvidence() }
        edit = editOriginal ?? { _, _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
        self.followup = followup ?? { _, _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
        delete = deleteOriginal ?? { _ in throw DiscordError.capabilityUnavailable(.missingConfiguration) }
    }

    /// Creates HTTP callback/continuation mechanics with independent initial REST admission ownership.
    /// - Parameters:
    ///   - interaction: Exact interaction whose token must match both clients' interaction credential.
    ///   - initialClient: Dedicated callback client/coordinator; do not share its queue with ordinary REST work.
    ///     Its rate authority must still coordinate the same token/resource/server scopes across workers.
    ///   - continuationClient: Client for original edits/follow-ups with independently bounded ordinary admission.
    ///   - clock: Same monotonic domain as both REST clients; per-call remaining time becomes its local deadline.
    /// - Returns: JSON-only sink using API v10 typed endpoints without Gateway imports. Ambiguous initial submissions
    ///   are never retried; complete 429 rejections retain the initial client's finite explicit rejection-retry policy.
    /// - Note: `InteractionHTTPApplication` reuses responder-owned bytes for inline HTTP instead. Custom delivery
    ///   retains the public typed initializer. Bounded uploads remain available through the underlying typed
    ///   endpoints and are not silently copied into these helpers.
    public static func rest<C: Clock>(interaction: Interaction, initialClient: RESTClient<C>,
        continuationClient: RESTClient<C>, clock: C) -> Self where C.Duration == Duration {
        rest(interaction: interaction, initialClient: initialClient, continuationClient: continuationClient,
             clock: clock, deadlines: nil)
    }

    /// Binds both REST paths to the socket receipt cutoffs supplied by the trusted Gateway adapter.
    /// - Parameters:
    ///   - interaction: Validated input and exact callback token.
    ///   - initialClient: Dedicated callback REST client.
    ///   - continuationClient: Independently bounded continuation REST client.
    ///   - clock: Shared transport clock used to compare remaining responder time.
    ///   - deadlines: Absolute initial and token cutoffs from one trusted receipt sample.
    /// - Returns: A sink with fresh per-claim callback evidence and no work started.
    package static func rest<C: Clock>(interaction: Interaction, initialClient: RESTClient<C>,
        continuationClient: RESTClient<C>, clock: C, deadlines: InteractionDeadlines<C.Instant>?) -> Self
        where C.Duration == Duration {
        Self(encodedInitialWithEvidence: { bytes, timeout, evidence in
            let now = clock.now
            let deadline = min(deadlines?.initial ?? now.advanced(by: timeout), now.advanced(by: timeout))
            let token = deadlines?.token
            let endpoint = try InteractionEndpoints.createValidatedResponse(interactionID: interaction.id,
                token: interaction.token, encodedResponse: bytes)
            _ = try await initialClient.executeCallback(endpoint, deadline: deadline,
                interactionExpiresAt: token, allowsRetries: true, evidence: evidence)
        }, interactionType: interaction.type.knownValue, editOriginal: { request, timeout in
            let now = clock.now, deadline = min(deadlines?.token ?? now.advanced(by: timeout), now.advanced(by: timeout))
            return try await continuationClient.execute(InteractionEndpoints.editOriginalResponse(
                applicationID: interaction.applicationID, token: interaction.token, request: request),
                deadline: deadline, interactionExpiresAt: deadlines?.token)
        }, followup: { request, timeout in
            let now = clock.now, deadline = min(deadlines?.token ?? now.advanced(by: timeout), now.advanced(by: timeout))
            return try await continuationClient.execute(InteractionEndpoints.createFollowup(
                applicationID: interaction.applicationID, token: interaction.token, request: request),
                deadline: deadline, interactionExpiresAt: deadlines?.token)
        }, deleteOriginal: { timeout in
            let now = clock.now, deadline = min(deadlines?.token ?? now.advanced(by: timeout), now.advanced(by: timeout))
            _ = try await continuationClient.execute(InteractionEndpoints.deleteOriginalResponse(
                applicationID: interaction.applicationID, token: interaction.token),
                deadline: deadline, interactionExpiresAt: deadlines?.token)
        })
    }
}
