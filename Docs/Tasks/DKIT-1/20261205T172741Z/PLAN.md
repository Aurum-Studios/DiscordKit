<!-- copyright:begin
File: Docs/Tasks/DKIT-1/20261205T172741Z/PLAN.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-1 · Bounded busy replies for trusted Gateway commands

[DiscordKit task](https://issues.aurum-studios.com/issue/DKIT-1) for [MINI-17 Phase 2](https://issues.aurum-studios.com/issue/MINI-17). Source base `ee3b9694207c71db2bc7d9cc4bde75126198d3cd`. The user approved this separate SDK implementation, tests, and an exact source review handoff on December 5, 2026.

1. **AC-1 · Compatible scheduling.** Keep the existing default queue, normal local slots, shared FIFO and event/byte bounds. Add an internal dispatcher path that decides once against immediately available local and shared normal admission. For an eligible overflow, admit at most one additional joined refusal child, with zero refusal waiters. Use an atomic nonwaiting shared permit operation that respects older waiters. Release all ownership on failure and cancellation.
2. **AC-2 · Trusted callback.** Expose explicit opt-in on the existing trusted adapter. Check receipt, application and supported slash/context-menu command shape. Use one existing responder, the original three-second deadline and a fixed private mentions-disabled reply. Keep autocomplete, component and modal queue behavior. Record closed outcomes, including delivered, excess, expiry, rate limiting, uncertainty and cancellation. Never dispatch or retry refused work. Keep established fatal owner-failure supervision.
3. **AC-3 · Validation and handoff.** Use Swift Testing and offline Gateway/HTTP peers to cover default behavior, local and shared pressure, eligibility, no late/duplicate response, refusal pressure, transport failures and joined shutdown. Check the affected Swift suites and API guide/examples. Record exact source and results for independent review. Release, tags, publication, and MiniCarson dependency adoption require a separate step.
