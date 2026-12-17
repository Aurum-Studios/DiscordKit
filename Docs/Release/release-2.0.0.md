<!-- copyright:begin
File: Docs/Release/release-2.0.0.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DiscordKit 2.0.0 candidate checklist

This working checklist targets LOCAL-2 product commit
`71d7ec20b6edc1a5a9d3a10866f996feafcb7de2` (tree
`1b8253de126bf0ec63bff3da42c8a8eb296742ea`). It is not a sealed release
candidate. The [draft coverage ledger](../Tasks/LOCAL-2/20261214T004410Z/coverage.json),
[draft schema-2 report](release-2.0.0-report.json) and
[local API decision](api-decision-2.0.0.json) retain open gates. Consult
[migration](../Migration.md), [draft changes](../Changelog-Draft.md),
[platform support](../PlatformSupport.md) and [verification](../Verification.md)
for behavior and exclusions.

## Observed local evidence

| Gate | Exact receipt | Scope and limit |
| --- | --- | --- |
| Finite reliability | Git-common manifest SHA-256 `efdf22ae090b9faac1d91811a57f751628f0b7191cb313956f963cefba6c8538`; report SHA-256 `ff2a02dde4b9f1e105f7d85ac0f45cbbadb556386702442dfe8537c3e9714e90`. | Ten arms each confirmed 40,961 eligible commands, two accelerated virtual weeks and eight fault rows; final owners zero. No uninterrupted seven-day Linux claim. |
| Downstream matrix | Git-common manifest SHA-256 `eb16d2fdbbd55db291c8c3255e48a75e2941b8446069aba0ef67786533d2a967`. | 56 exit-zero commands, 14 job receipts, 13 example builds, 21 cleanups, seven offline smokes, 26+3 compiler fixtures, Python and browser tests. Scripted/offline scope only. |
| Root and disjoint inventory | Complete six-root-budget Git-common manifest SHA-256 `bdbaf0c20319e14ce4294d091c3ffb0fea44098a6192577886e3d435bd4e626b`; observed preservation exit SHA-256 `881010da1e6b35ff8289ef57ff3af4e15e328dff89ec16f45d1709b76838cdc1`; tracked inventory bytes SHA-256 `3e29dac5e4c9aec4ded5f8319da3a723542cce4d077e3f22b2ea1507af0e45d6`. | Five default/native gates passed; 15 disjoint jobs selected 4,634, passed 4,624 and excluded ten. Two MLS opt-ins and eight nonrequired CI Python skips remain exclusions. |
| Local T26 API | Git-common manifest SHA-256 `80e0084de21a78da8e495c8481edb7c32b77603f75a7a1552870eaaabbd1b4c6`; result SHA-256 `05b9a0379adbce9c29888d716c50e2a595a5dd3a0df24151f61eb57697d6e5ff`; observed retention exit SHA-256 `adbe34272632d800a044b2ffbc73db6252e454adfdbe776e3f8f891ca469cfe9`. | Apple Swift 6.4.2 compares to the reviewed `v1.1.69` source anchor and requires the 2.0.0 major increment. Hosted Swift 6.4.1 remains unverified. |
| Cold DocC | Separate attempt-1 and attempt-2 Git-common manifest SHA-256 values `96c7a59e572ece1434f09cef5b799f4083ea4a245dd23b4cacf5ba2012810d99` and `8a8a68d4ea01ee3bb21591bcc3bba60e2966702c5aa13ed6f4193212502e8bcf`. | Two fresh source exports each passed strict 33+1+2 conversions, 36 module roots, API references and 41 navigation routes. Raw archive byte comparison failed separately; a reviewed normalized semantic comparison passed. |
| Rendered P4-D3 | Private typed receipt SHA-256 `53bd5c1d654d746eac6f6acda00b24224094de955ce735e24d92f71b409c63d4`; Git-common companion manifest SHA-256 `573f114e8bdf7930a932ad3c080cb8dbeccf7af06e2872bc2560be9e7a314e02`. | Both rendered page hashes and the abstract were inspected. The raw comparison failure SHA-256 `ca4b7940dd5e1f4fb351eb88af4614c085b2167c5b0640c38dc2909343db688c` remains separate from normalized pass SHA-256 `11ab3c5f573150fcc65d88e24de4d124f9e7a246763c77b5a7aad380686883e1`. |
| CI and documentation | Java 21/Maven 3.9.16 local CI manifest SHA-256 `7350130ce18ecec8356cf475b9eff931217bda2346c49da96eb6aa0212f02083`; December 17 noncompiler manifest SHA-256 `55bc8af9e83570d78886c4666abbcca99412b108fa7a776c1d99f86f57402781`. Documentation tool, CLI, graph and site terminal SHA-256 values are `4d0d7139a74a4006517c546b5c4212f5423a62ae94e3505f6dca8d113a0dd48d`, `c27fd24690785cbe0ccf5922dabca8770b875c95e1a75e5eaadfc1f9f19d76a5`, `ca8b841ad5f0eec3d653d30dfd1e9e5199174958a281fd401df464f97e36ef43` and `ec4d6724b13355e18d4e2b0c4621a75b23904bd04583f11e441f96c44af6894e`. | Local static, offline and archive checks only. The site receipt proves a build and file inventory; the cold DocC receipts prove module roots and routes. |
| Resource admission | Complete-root guard SHA-256 `e6d913c8a8744f93cf8c77b9593012fd6c2d641559c682bb6e38beb760d688c7`. | The successful root, T26 and cold export receipts each name all six extra roots and the appropriate reserved peak under the 20 GiB aggregate cap. |

The first root attempt was interrupted after its individual commands; attempt 4
failed receipt scratch-path validation; attempt 5 passed commands but omitted
known Maven roots from its budget admission. Those attempts retain separate
diagnostic bundles and do not certify the candidate. The complete-budget
attempt 6 is the root receipt above. The earlier 36b API and DocC receipts
remain historical.

## Local gates still open

- The local all-16 source-proof audit passed with receipt SHA-256
  `ec512984cc94dd97f2dc1a89742df327c05497b8e9a65c3cb40d99f60479e6c3`.
  The source report marks 16 local checks passed and 15 unverified;
  it requires a separate external candidate seal.
- The official C1 77-row negative matrix passed with aggregate receipt
  SHA-256 `a766f2ec273979969c163e3778387cf9fcd22ea40574e87e5a1cf1f86472124f`.
  The preliminary C01-C11 input audit passed on C1 with receipt SHA-256
  `9ed6c2bfda2e7458bf493ddc7618ba88e6c6bbe2a7a60c61148ca0a7dbffac89`;
  it is not the strict final correction audit. The C2 matrix recheck and
  strict audit follow this commit. P4-D1 and P4-D3 retain typed receipts.
  AC-V04 stays explicitly unverified as a hosted handoff; no skipped test is a pass.
- Commit the final documentation-only descendant, rerun affected T26/T27b,
  links and documentation checks on that exact SHA, inspect the complete diff
  and history, and write a separate external local candidate seal.

## Repository and hosted stages

This work stops at the local T30 handoff. Later repository stages require
independent `discordkit-review`, then `discordkit-docs` and independent
review of its final SHA. Protected integration requires reconciling current
main and validating the combined candidate. Hosted macOS and Linux platform
jobs precede all builds;
all builds precede complete disjoint test and documentation jobs. Require
same-chain artifacts, a complete default-branch schema-2 certification,
successful nonpersonal certification and **named human TeamCity approval**.
Do not self-approve. Verify source archive, checksum, manifest, tag target,
release and assets by provider read-back before treating
`v2.0.0+<certification-number>` as published.

MiniCarson is unchanged. Its uninterrupted seven-day Linux run, consumer
qualification and rollout are separate adoption gates. LOCAL-2 has no invented
DKIT issue or Knowledge Base publication.

## API and release limits

The December 16 Aurum MCP Portal read-back, SHA-256
`be8503ddcff58da9b7457bc56738c9aefce7487946c95026374a0814c8568d0f`,
found published stable `v1.1.69` at commit
`8bfc38b5d6956340442cb7e92e66678f25176846`. Recheck that authority at
promotion. The tracked draft API decision keeps hosted Swift 6.4.1 explicitly
unverified; local Swift 6.4.2 cannot certify a different hosted compiler.
