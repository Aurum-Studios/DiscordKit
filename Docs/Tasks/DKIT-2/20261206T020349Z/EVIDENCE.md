<!-- copyright:begin
File: Docs/Tasks/DKIT-2/20261206T020349Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-2 evidence

## Planning evidence

- The written Discord changelog and resource reference establish the bot-join
  use case, the optional nonnullable User shape and possible future uses.
  Gateway create and update refer to the Message resource.
  [Changelog](https://docs.discord.com/developers/change-log#message-actor-field-for-bot-join-messages) ·
  [Message structure](https://docs.discord.com/developers/resources/message#message-object-message-structure) ·
  [Gateway update](https://docs.discord.com/developers/events/gateway-events#message-update) ·
  [Pinned reference diff](https://github.com/discord/discord-api-docs/commit/0a2391b708a3fc52440c0410ef9b884aa1d9baf8)
- Read-only source and test inspection at
  `a63def878341ac6df6a5daba33d483857649dabb` confirmed the shared REST/create
  projection, independent sparse update, existing User model and fixture
  harnesses. `git ls-remote --heads origin refs/heads/main` returned the base.
- The planning host reported arm64 Apple Swift 6.4.2. The product build, test
  and DocC commands are scheduled for implementation. Planning checks cover
  the task records, their links, Git scope and copyright notices.

## Acceptance coverage

| ID | Status at planning handoff |
| --- | --- |
| AC-1 | REST and Gateway create entry points identified. Paired transport and dispatch fixture pending. |
| AC-2 | Sparse Gateway update entry point identified. Actor-only update fixture pending. |
| AC-3 | Existing presence and sanitized error conventions confirmed. Legacy, future type and invalid actor fixtures pending. |
| AC-4 | Reference, guide and parity targets identified. Updates and rendered checks pending. |

## Receipts and cleanup

The exact commit, tracker observation, and planning worktree disposition are
recorded in `dkit-receipts/DKIT-2/20261206T020349Z/` under the Git common
directory. Implementation validation, independent source review and delivery
receipts are pending their respective stages.
