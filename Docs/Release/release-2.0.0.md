<!-- copyright:begin
File: Docs/Release/release-2.0.0.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DiscordKit 2.0.0 candidate checklist

This local checklist records the clean LOCAL-2 product source
`f00e67126fe79b3b2c5f63435ad5119b76e22777` (tree
`a06078c44869e0c0b0bdbc0913e456ced8f3be2e`). This tracked record
binds the tested product; separate postcommit receipts identify the exact
Docs-only candidate SHA and external local seal. The authoritative stable release
observed through Aurum MCP on 17 December 2026 is `v1.1.69` at
`8bfc38b5d6956340442cb7e92e66678f25176846`; recheck it at promotion.

## Source-bound local evidence

| Gate | Retained receipt | Observed scope |
| --- | --- | --- |
| Finite reliability | Git-common `20261214T004410Z-review-reseal-t29-f00e-local/manifest.json`, SHA-256 `5ac2392ffca277486225bf43c1bff522315ee4a191037421798623226c519502` | Ten arms of 40,961 rounds, 409,610 eligible and confirmed operations, eight fault rows, two accelerated virtual weeks and zero final owners. This is not the separate seven-day Linux adoption run. |
| Downstream | Git-common `20261214T004410Z-review-reseal-downstream-f00e-composite-local/manifest.json`, SHA-256 `4d2c556bc896bc32f9752054cb1d87d4520473186be78677c4de7b76504170c2` | Three-attempt composite: 56 exit-zero commands, 14 local jobs, offline examples and fixtures; two prior failures remain separate. |
| Root and inventory | Git-common root manifest SHA-256 `a9c3dc641820a670e52f26a8317e378cf9b19d538c942a12412d1df4c04f303b`; inventory manifest SHA-256 `a8d491aaf06abb58849bff2be79ce403d4e401af08b313be079984a6e5457185`; inventory SHA-256 `b69eb289fbc7b08bcd379b3e67e34341c4bcc3e7e99b68552801ac69eb2ad751` | Five default/native root gates and 15 disjoint jobs. 4,641 selected, 4,631 passed and ten explicitly excluded, including two native MLS opt-ins and eight CI Python diagnostics. |
| Local CI and noncompiler | Git-common CI manifest SHA-256 `27a34f45e6b3295a055d0bae5d8b6b4d4e11af9ece0ece1b6941a113d42bbb44`; noncompiler manifest SHA-256 `1ffae4c45c72aabc1be142b2efabac8cb82514b04e095b99e76d11c8f2204e99` | Java 21/Maven 3.9.16 local TeamCity DSL and wiring checks; nine local maintenance, examples, offline Knowledge Base, copyright and source checks. No hosted job is claimed. |
| Local T26 API | Git-common manifest SHA-256 `57af5d805254722ff29e4d0ddfafceff134a26e66678366123f1cd2b5724332f`; result SHA-256 `7756e45c1ef9af1546cf565df08d3718a17cc9786c160dd6a844ba75f123d001` | Apple Swift 6.4.2 and macOS SDK 27.2 comparison requires the 2.0.0 major increment. Hosted Swift 6.4.1 remains unverified. |
| Cold DocC, two attempts | Git-common manifests SHA-256 `04972fc42d22bf85ad7cad5b320e039fa5c3edf812970e98ec4295fdb5b2fdee`, `c06bb96dc0599ec607068e8528531d447bb8c6badae7d3b085501fe538dc0b55`; comparison SHA-256 `41ea8cf3b688fc5f523a1b9eae47c60f74d8e15e95aaa648984d38e01f513e3a` | Both clean exports yielded 36 modules and 34,600 files; rendered content matches semantically after three generated-index normalizations, while raw archive bytes differ. |
| Documentation site | Local terminal SHA-256 `4ac1c51ee9764b7a2c77f1517832371629ae7f2e482fa54f644340fde175dcb0`; inventory SHA-256 `33153cb6b14295bd0fcabbeb4ba76e53edf735f1a360871f9ebabeb09f6cf7f3`; selected rendered page audit SHA-256 `ffa93c61633cfe27e6529b143d33c63323c64bee0a411d151ed7dc6fa8122181` | Standalone archive of 34,600 files, separate from the cold exports. |
| All-16 source proof | Local audit receipt SHA-256 `443f312baf914f54f3653194e5af863fbb562d3bbf38ac65f1eed75f5ce137ec` | Sixteen checks and seventeen typed sidecars replayed against the tested source. |

The two rejected review inputs remain preserved: the first verdict was
**changes required**; the second stopped without an acceptance verdict.
Commits `44d5427a7541b095a7c8a2f7ded48744e37f8492`,
`d53211d271bdbb8f5ff716d5faa833ee0ae5723c` and
`f00e67126fe79b3b2c5f63435ad5119b76e22777` contain the corrections
and test case-map pin. The user expressly waived another independent source
or documentation review for 2.0.0. This is a **waived review gate**, not an
accepted review. Later findings may be triaged for a 2.0.1 update.

## Remaining local gate

The provisional 77-row negative matrix is a prerequisite for committing
these records. The exact Docs-only descendant then requires affected
T26/T27 and link checks. The official matrix, C01–C11 correction audit,
full base-to-candidate diff and candidate-suffixed external seal bind
the final local outcome through separate read-back receipts. Failed
attempts retain their own receipts and cannot count as passes.

## Integration and release handoff

After the exact local seal, use protected integration with a verified current
main and validate the combined candidate. Hosted macOS and Linux platform
jobs precede all builds; all builds precede the complete disjoint tests and
documentation jobs. Require exact same-chain artifacts, a complete
default-branch schema-2 certification, and the named human TeamCity approval.
Do not self-approve. Prepare the source archive, checksum, manifest and
`v2.0.0+<certification-number>` tag inputs for read-back before publication.

The uninterrupted seven-day Linux run, MiniCarson consumer qualification and
rollout remain separate adoption gates. This run does not create a DKIT issue,
publish Knowledge Base content or change MiniCarson.

## Limits

Local checks cannot establish Linux/native platform success, hosted Swift
6.4.1 parity, live Discord operation, cryptographic review, production
performance or release publication. The ten test exclusions remain visible.
