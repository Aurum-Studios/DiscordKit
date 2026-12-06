<!-- copyright:begin
File: Tools/DAVEInterop/ProposalBatches/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DAVE proposal-batch reference fixtures

These optional native tests run synthetic DAVE v1 sessions in the pinned
libdave GoogleTest executable. Each scenario compares proposal reference
coverage or Commit selection as well as whether a response was produced.
The regular Swift suites exercise the corresponding behavior without a
native executable or network. [Swift fixtures](../../../Tests/DiscordDAVETests/DAVEProposalBatchTests.swift)

## Prepare the reference

Use clean repositories checked out at the following revisions. The fixture
configuration verifies the libdave revision and clean checkout. The reference
dependency prefix must also contain an install of the pinned MLS++ tree,
OpenSSL 3, GoogleTest and nlohmann JSON. [Upstream dependency overlay](https://github.com/discord/libdave/tree/b5463c443df74db75a713c775b09a847621e6d62/cpp/vcpkg-alts/overlay-ports/mlspp)

| Source | Revision |
| --- | --- |
| discord/libdave `v1.3.0/cpp` | `b5463c443df74db75a713c775b09a847621e6d62` |
| cisco/mlspp overlay source | `1cc50a124a3bc4e143a787ec934280dc70c1034d` |
| googletest `v1.17.0` | `52eb8108c5bdec04579160ae17225d66034bd723` |
| nlohmann/json `v3.12.0` | `55f93686c01528224f448c19128836e7df245f72` |

When preparing MLS++ outside vcpkg, archive the pinned revision into scratch.
Apply the upstream overlay to that copy by removing the `mls_ds` and
`mls_vectors` `add_subdirectory` entries from `lib/CMakeLists.txt` and passing
`DISABLE_GREASE=ON` and `MLS_CXX_NAMESPACE=mlspp`. The overlay leaves the pinned
checkout clean. Install into the isolated dependency prefix using the same
OpenSSL build as libdave. The recorded macOS run used Apple clang 21.0.0,
CMake 4.2.3 and OpenSSL 3.5.10.

Set `reference_source` to the libdave checkout, `reference_build` to fresh
build scratch, `reference_dependencies` to the dependency prefix and
`reference_openssl` to the OpenSSL root. Run from the DiscordKit repository
root after provisioning. The CMake hook attaches the fixture sources and
makes the direct OpenSSL header include available to the upstream `xssl`
test when OpenSSL lives in an isolated prefix.

```sh
cmake -S "$reference_source/cpp" -B "$reference_build" \
  -DTESTING=ON -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_PREFIX_PATH="$reference_dependencies" \
  -DOPENSSL_ROOT_DIR="$reference_openssl" -DOPENSSL_USE_STATIC_LIBS=TRUE \
  -DCMAKE_PROJECT_libdave_INCLUDE="$PWD/Tools/DAVEInterop/ProposalBatches/ReferenceFixtures.cmake"
cmake --build "$reference_build" --target libdave_test --parallel 3

reference_cases='MlsSessionTests.SessionFailedProposalBatchIsNotQueued'
reference_cases="$reference_cases:MlsSessionTests.SessionFailedAppendLeavesProposalStateUntouched"
reference_cases="$reference_cases:MlsSessionTests.SessionRevokeOfUnknownRefIsRefused"
reference_cases="$reference_cases:MlsSessionTests.SessionDuplicateAddIsRefused"
reference_cases="$reference_cases:MlsSessionTests.SessionEmptyQueueDoesNotCommit"
reference_cases="$reference_cases:MlsSessionTests.SessionEmptyAppendRecommitsQueuedProposals"
reference_cases="$reference_cases:MlsSessionTests.SessionEmptyAppendWithStaleQueuedAddKeepsQueue"
reference_cases="$reference_cases:MlsSessionTests.SessionRevokeDoesNotCommitStaleQueuedAdd"
reference_cases="$reference_cases:MlsSessionTests.SessionAppendWithStaleQueuedAddIsRefused"
reference_cases="$reference_cases:MlsSessionTests.SessionCommitRemovingDisconnectedUserIsAccepted"
"$reference_build/test/libdave_test" --gtest_filter="$reference_cases:DKIT10ProposalBatches.*"
```

## Fixture recipes and effects

| Scenario | Observable libdave result |
| --- | --- |
| Late invalid append | Keeps the former queue. The exact earlier commit remains selectable, and a separate replay with a valid subsequent append includes only the retained and newly valid proposals. |
| Existing or repeated proposal ref | Refuses the entire append. Recommit covers the previous valid references. |
| Known plus unknown revoke, or repeated revoke | Refuses the entire revoke. The exact earlier Commit remains selectable. A separate empty append can still recommit the previous references. |
| Valid multi-entry append and revoke | The append commits all references in delivery order. The revoke commits the remaining references and selection applies that membership change. |
| Empty operation or revoke to empty | Produces no response or failure callback when the queue is empty. An empty operation while proposals remain emits a new candidate covering those refs. |
| Stale queued Add | Refuses an unrelated append, revoke or empty operation when it would leave a stale Add queued. Revoking the stale Add enables the valid remainder. |
| Candidate construction failure | Two distinct authenticated references to one KeyPackage cannot form a valid Commit. The exact earlier candidate remains selectable. |
| Local self removal | The removed member refuses its own batch and rejects the surviving committer's later selection. DiscordKit's existing recovery instead accepts a valid removal without emitting a local candidate. |
| Trailing byte after the vector | libdave accepts the append vector and commits the expected refs. DiscordKit requires complete opcode-27 body consumption. |

The reference uses transient synthetic keys and random signatures. Compare the
observed effects and reference sets within each execution and discard raw
native logs when recording evidence. This reproduces proposal admission and
Commit construction with the pinned library. Complete DAVE client
interoperability, live Discord acceptance and independent cryptographic review
are separate qualification.
