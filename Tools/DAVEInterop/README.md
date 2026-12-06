<!--
File: Tools/DAVEInterop/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Offline DAVE interoperability

## Initial candidate with Cisco MLS++

This explicit development tool uses unmodified
[Cisco MLS++](https://github.com/cisco/mlspp/tree/fc724c3100ce3b5d8565dbd6d93648a440991a8c)
revision `fc724c3100ce3b5d8565dbd6d93648a440991a8c` as an independent decoder,
signature/reference verifier and Welcome recipient. It is never selected by a
DiscordKit product or ordinary test run. No source is vendored and the tool never
fetches dependencies. CMake rejects a different or dirty reference checkout.

Provision CMake 3.20+, a C++17 compiler, OpenSSL 1.1.1+ (tested with 3.0.18),
nlohmann-json (tested with 3.11.3), and the pinned MLS++ checkout explicitly.
Keep external build directories outside that clean checkout. For example, with
those dependencies already provisioned:

```sh
cmake -S Tools/DAVEInterop -B .build/dave-interop-native \
  -DMLSPP_SOURCE=/path/to/clean/mlspp \
  -DCMAKE_PREFIX_PATH=/path/to/dependency/prefix \
  -DCMAKE_BUILD_TYPE=Release
cmake --build .build/dave-interop-native --target DAVEInterop -j 8
DISCORDKIT_DAVE_INTEROP_EXECUTABLE="$PWD/.build/dave-interop-native/DAVEInterop" \
  swift test --filter MLSNativeDAVEInteropTests
```

OpenSSL may instead be selected explicitly with `OPENSSL_INCLUDE_DIR`,
`OPENSSL_CRYPTO_LIBRARY` and `OPENSSL_SSL_LIBRARY`. The Apple Swift 6.4 toolchain
used for the recorded run requires the repository's normal writable caches and
local execution permissions. The opt-in Swift test is available on macOS/Linux;
only macOS arm64 was run here. No CI pass is implied by these commands.

Each of the five test cases launches a fresh native recipient. The native process
retains its own generated signing, leaf and invitation private keys and emits
only a public KeyPackage over an anonymous pipe. Swift constructs the initial
DAVE-profile group and external Add, prepares a candidate, selects its exact echo
locally and sends synthetic public messages plus a transient expected epoch
authenticator to the native process through another anonymous pipe. No private
key crosses the process boundary. No messages or secrets are written to fixture
files, command arguments or diagnostic output. The reference child has a
15-second watchdog and is joined on every exit.

The reference independently checks:

- Complete versioned public MLSMessage followed immediately by a **bare** Welcome,
  exact consumption and byte-identical reserialization.
- Group ID, epoch zero, member sender zero, external Add signature and proposal
  reference, and the public commit signature under the initial GroupContext.
- A fresh UpdatePath retaining the original signer credential/key, its leaf
  signature, ciphersuite and exact Welcome recipient reference.
- Inline-tree Welcome join with MLS++'s tree, signature, HPKE, key-schedule and
  confirmation validation, followed by matching epoch-one authenticator bytes.
- Rejection of a wrapped Welcome, truncation, modified commit signature and
  modified encrypted Welcome.

The native process prints only `accepted` or `rejected:` plus a fixed stage;
the public-package startup line stays inside the test pipe. It deliberately does
not log native exception descriptions. The initial commit's membership MAC
cannot be independently checked without the creator's prior secret; this test
neither exports that secret nor claims that check. Full peer commit acceptance,
all membership transitions, DAVE media, native libdave session behavior, live
Discord acceptance and independent cryptographic review remain separate gates.
See [the scoped follow-up](../../Docs/DAVE.md).

## Offline libdave same-epoch selection

`DAVELibdaveSessionOracle` runs actual libdave v1.3.0/cpp session logic in a
local fixture process. Use the clean release commit
[`b5463c443df74db75a713c775b09a847621e6d62`](https://github.com/discord/libdave/tree/b5463c443df74db75a713c775b09a847621e6d62)
and the release's
[MLS++ overlay](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/vcpkg-alts/overlay-ports/mlspp/portfile.cmake)
at `1cc50a124a3bc4e143a787ec934280dc70c1034d`. The build checks the release
checkout and links it statically with persistence disabled. Use a different build
directory from the Cisco MLS++ initial-candidate tool above. SwiftPM can run
ordinary tests without either native executable.

### Provision and build

Set `libdave_dir` to the verified clean release checkout and `interop_out` to an
owned absolute build root. Install the release's native dependencies under
`deps_dir`, including GoogleTest to run libdave's upstream tests. Use
`openssl_dir` for the installed OpenSSL prefix. The release
[OpenSSL 3 manifest](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/vcpkg-alts/openssl_3/vcpkg.json)
pins OpenSSL 3.0.7. You can use the release vcpkg toolchain and manifest, or
preinstall dependencies through their CMake build with `MLS_CXX_NAMESPACE=mlspp`
and `DISABLE_GREASE=ON` for MLS++. With a manual install, apply the two source
list exclusions in the release overlay to a disposable copy of MLS++ before
building it. For the manual build, use nlohmann-json 3.12.0
(`55f93686c01528224f448c19128836e7df245f72`) and GoogleTest 1.17.0
(`52eb8108c5bdec04579160ae17225d66034bd723`). The OpenSSL 3.0.7 release
archive SHA-256 is
`83049d042a260e696f62406ac5c08bf706fd84383f945cf21bd61e9ed95c396e`.

```sh
cmake -S Tools/DAVEInterop -B "$interop_out/session" \
  -DLIBDAVE_SOURCE="$libdave_dir" -DTESTING=ON \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$deps_dir" \
  -DOPENSSL_ROOT_DIR="$openssl_dir" -DOPENSSL_USE_STATIC_LIBS=TRUE
cmake --build "$interop_out/session" --parallel 2 \
  --target DAVELibdaveSessionOracle libdave_test
```

For vcpkg, supply `CMAKE_TOOLCHAIN_FILE` from the pinned vcpkg checkout and
`VCPKG_MANIFEST_DIR` from the release's `cpp/vcpkg-alts/openssl_3` path in place
of the manually installed prefixes. Verify the vcpkg checkout matches the
release's `cpp/vcpkg` gitlink. The fixture itself requires no package restore
once the native dependencies have been provisioned. Set `TESTING=OFF` and build
only `DAVELibdaveSessionOracle` when GoogleTest is unavailable.

### Run the offline reference and Swift scenarios

Run the upstream earliest/latest, revoked and capacity tests against the exact
release. Pass the absolute path to the newly built adapter and require that
both cases of `MLSLibDAVESelectionTests.selectsEitherApplicableCandidate(_:)`
run in the Swift result. A run without the executable skips this opt-in case.
The upstream test driver can emit verbose synthetic wire logs. Filter for its
GoogleTest status lines and preserve the test exit status.

```sh
set -o pipefail
"$interop_out/session/libdave/test/libdave_test" --gtest_filter='MlsSessionTests.SessionOwnEarlierPreparedCommitUsesItsCachedState:MlsSessionTests.SessionOwnLatestPreparedCommitUsesCachedState:MlsSessionTests.SessionOwnCommitReferencingRevokedProposalIsRejected:MlsSessionTests.SessionRetainsBoundedOutboundCommits' \
  | awk '/^\[[ =-]+\]|^\[[[:space:]]*(RUN|OK|FAILED|PASSED)[[:space:]]+\]/ { print }
         /^\[[[:space:]]*OK[[:space:]]+\]/ { passed++ }
         END { if (passed != 4) exit 1 }'
DISCORDKIT_LIBDAVE_SESSION_ORACLE="$interop_out/session/DAVELibdaveSessionOracle" \
  swift test --force-resolved-versions --filter MLSLibDAVESelectionTests
```

The Swift fixture starts fresh native peers and exchanges commands over anonymous
pipes. A session emits a bare KeyPackage, joins a bare Welcome and processes
proposal vectors under the production append/revoke operation byte. An
established peer processes the selected complete MLSMessage through libdave.
Another native peer joins the exact paired Welcome. Both project their native
roster and current epoch authenticator for comparison. The installed libdave
interface exposes the authenticator, so the Swift fixture observes its own epoch
number and checks agreement through the independent authenticator and roster.
Native code limits commands and wire sizes, discards all libdave diagnostics and
returns only bounded fixture responses. Run the Swift fixture with the verified
adapter built above. Its watchdog requests SIGTERM after 15 seconds, and the
Swift owner joins the child at exit. A different executable that ignores SIGTERM
can leave the fixture waiting. Keep transcripts in memory and record build revisions,
commands, adapter digest and test outcomes in the task evidence. This covers
synthetic established-epoch selection and Welcome interoperability. Hosted
qualification, live Voice signaling and independent cryptographic review have
their own evidence.
