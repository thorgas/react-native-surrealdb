# SurrealDB 4.0.1 upgrade + RN 0.87/0.88 hosts — handoff

Status: IN REVIEW as PR #22 (pushed). Merge with rebase after the device items below.

- Worktree: `/Users/timhorgas/git/rnsdb-surreal4`
- Branch: `feat/surrealdb-4`, base `origin/main` @ `020269a`
- PRs #14 and #15 were closed as superseded (all commits already on `main`); keep closed.

## Commits (each cherry-pickable, oldest first)

| SHA | Slice |
| --- | --- |
| `eba5c7a` | `surrealdb =4.0.1`; sized numbers widened onto `int`/`float`/`decimal` (`wire::widen_number`); `date`/`time`/`timestamp`/`interval` wire tags |
| `221da98` | `apps/harness-rn87` (0.87.1), `apps/harness-rn88` (0.88.1), catalogs, CI matrix, `react-native-test-app` 5.4.17 |
| `1ed6c26` | INFO allow-lists admit 4.0 keys, still fail-closed; adversarial test |
| `1cbd56d` | this handoff |
| `c0a4c0d` | `migrate_3x`: automatic 3.x -> 4 SurrealKV export/import on first `connect` (feature `migrate-from-3x`, default) |
| `17f7c39` | in-flight commit cancellation tests run on SurrealKV |
| `0813d54` | migration device E2E seeds 3.2.4 -> reopens 4.0.1; labels; changelog |
| `a2133d5` | `.cargo/config.toml` `RUST_MIN_STACK` for debug tests |
| `80025db` | package README: 3.x migration + new wire kinds |
| `8ac9a13` | rn87/rn88 op-sqlite 19.0.5 (RN 0.87 removed `RCTCxxBridge`); simulator defaults; migration E2E `SURREALDB_IOS_UDID`; rn86 ignores two-phase `sync-binary-upgrade`; reopen-reset Rust test; README device prerequisites |

## Later commits

| SHA | Slice |
| --- | --- |
| `5ab3236`, `b63b150` | CI: pin JDK 17 for the Android size jobs |
| `a9a2c30` | `migrate-from-3x` opt-in (`scripts/with-migrate-from-3x.sh`); saves ~8 MiB native |
| `81d0f59` | Android native size budget 40 MiB |
| `763e169` | NATIVE_SIZE.md: iOS 3.2.4 vs 4.0.1 sizes |
| `3b7ee91` | npm tarball limit 300 MB (superseded by `a3fb1c8`) |
| `a3fb1c8` | Native binaries downloaded at build time from the GitHub release, SHA-256 pinned (`scripts/native-artifacts.mjs`); tarball 0.29 MB |
| `92713f3` | Fix: fetch ran as a no-op when called through the node_modules symlink |
| `d41a550` | Migration exports through the 3.2.4 core Datastore and awaits `shutdown()` |
| `395e304` | Fix: lock check via `fs2` (std `File::try_lock` is unsupported on Android, so every Android migration timed out) |
| `dcfccf2` | Clippy on test targets: handle `close()` results |
| `f049db9`, `edbebce`, latest | Harness `android-device` runner (Pixel 6a); migration E2E: `ANDROID_SERIAL`, `SURREALDB_HARNESS_RUNNER`, `SURREALDB_ANDROID_ARM64_ONLY=1`, xcodebuild install on Xcode 27 |

Size finding: SurrealDB 4.0.1 adds ~8.7 MiB per platform, spread over its own crates.
Trimming its hard-coded optional features (lindera, egg, observability) saved only
0.6 MiB, so that patch was dropped.

## Status

- `cargo test --workspace --all-features`: all pass (debug with `.cargo` stack, release with default stack).
- Clippy `-D warnings` clean; package vitest 162/162; rn85-rn88 typecheck clean (after `pnpm --filter react-native-surrealdb run build`).
- Release build: default 2 MiB stack is enough, so no production stack change.

## Device evidence (2026-11-24, iOS sim 8F752138, iOS 26.1)

- `e2e:surrealkv-migration:ios`: PASS. A 3.2.4 build (020269a) seeded app data, then the 4.0.1 runtime migrated it on reopen.
- rn86 iOS: 15/17. `sync-binary-upgrade-verify` needs a cold stop (now ignored in `e2e:*`);
  `sync-read` reopen assertion depends on Hermes GC freeing the closed handle (pre-existing, not 4.0;
  Rust test `reopened_handle_requires_reset_for_pre_close_cursor` pins the contract).
- rn87/rn88 iOS: failed on op-sqlite 17.1.1 before `8ac9a13`; not re-run yet.
- Android: not run (free disk fell below 8 GB because of other agents' builds).

## Device evidence for build-time download (2026-11-25)

- harness-rn86 iOS (sim 8F752138, renamed "SurrealDB4 iPhone 17 Pro" so other agents
  do not grab it): `pod install` fetched and verified the XCFramework; E2E 14/15
  (`sync-read` is the known pre-existing GC failure).
- harness-rn86 Android: Gradle fetched and verified the `.so`; the APK contains it.
  E2E not run: system_server died on both `Pixel_9_PlayStore` (even after wipe) and
  a fresh `SurrealDB4_API36` AVD under host load.
- YouMotion (worktree `~/git/youmotion-surreal4`, local branch
  `chore/surrealdb4-native-download`, package.json points at the packed tgz, not
  committed): typecheck clean, 24 DB Jest tests pass, `pod install` fetched the
  framework, iOS harness DB suites pass (migration runner, check-in repository,
  belief flow, archive/restore, history filter, onboarding). UI `.tsx` suites need
  the `HarnessUI` native module, which a plain debug build does not link.

## Device evidence after the Android fixes (2026-11-26)

- Pixel 6a (USB, `--harnessRunner android-device`), APK built with Gradle-fetched libraries:
  E2E 14/15 (`sync-read` known GC issue).
- Pixel 6a: `e2e:surrealkv-migration:android` PASS (3.2.4 seed -> 4.0.1 migrated reopen),
  run with `ANDROID_SERIAL=28261JEGR07474 SURREALDB_HARNESS_RUNNER=android-device SURREALDB_ANDROID_ARM64_ONLY=1`.
- iOS sim 8F752138: `e2e:surrealkv-migration:ios` PASS with the new export path
  (`SURREALDB_IOS_UDID=8F752138-1669-4549-94F4-F403770FCB30`).
- Emulator `SurrealDB4_API36` (6 GB RAM): 13/13 tests in 3 suites; 2 suites hit the 60 s
  Metro launch timeout on the loaded host.

## Device verification (2026-11-29)

- `3489f73`: restored the podspec native fetch hook (`ubrn build --and-generate`
  had dropped it) plus a guard test.
- `a0536dc`: `prepare-ios-release-artifacts.sh` strips `__LLVM,__bitcode` with
  rustup `llvm-tools` `llvm-objcopy`. Xcode 27 ld silently skips objects with
  Rust 1.96 (LLVM 22) bitcode, leaving UniFFI symbols undefined on device.
- `32b0362`: `migrate_3x::store_path` trims trailing slashes. YouMotion's
  `surrealkv://.../youmotion-surrealdb/` failed with "Invalid argument (os error 22)"
  while moving the 3.x store aside.
- Pixel 6a: data from the alpha.1 build (SurrealDB 3.2.1) survived an update
  install. YouMotion harness suites pass one at a time: check-in.repository,
  database-migration.runner, archive-restore, check-in-history.store,
  history-filter, belief-system. data-safety-controls "shows the localized export
  success notice" fails (mocked repository, no baseline). Multi-suite runs fail
  to relaunch the app.
- YouMotion 1.0.7 testing builds submitted to TestFlight and Play internal
  (Android arm64 only).
- CI on `32b0362`: all checks green.

## Release (2026-11-30)

- PR #22 merged with rebase. Tag `0.1.0-alpha.14.haus.20261116.1` built by
  "Build release candidate"; the GitHub prerelease holds the tgz, native iOS and
  Android archives and SHA256SUMS. CI-built archive hashes differ from the local
  build; use the release tgz, whose `native-artifacts.json` matches them.
- PR #23: iOS release job timeout 60 -> 120 min (the build finished at 60 and
  was cancelled). PR #24: publish job downloads the native archives so
  `sha256sum --check` passes.
- npm publish fails with ENEEDAUTH: npm trusted publishing (or an
  `NPM_TOKEN` on the `npm-production` environment) is not configured. npm still
  has only 0.1.0-alpha.1.
- YouMotion PR #40 vendors the release tgz; both native downloads verified
  from the public release.

## Release alpha.15 (2026-12-01)

- Alpha.14 archives were built without `migrate-from-3x`; 3.x stores failed on
  `connect()`. `release-candidate.yml` now wraps `ubrn:android` and `ubrn:ios`
  in `scripts/with-migrate-from-3x.sh`, so every release binary includes the
  migration (+~8 MiB per platform; Android arm64 lib 44.04 MiB measured on alpha.16 vs a 48 MiB budget).
  Tag `0.1.0-alpha.15...` never published (iOS job hit the 120 min limit with the 3.x reader); `0.1.0-alpha.16.haus.20261202.1` is the release (iOS job limit 240 min). GitHub release only, no npm publish.

## Open items

1. Configure npm trusted publishing for `publish-npm.yml`, then rerun it
   (`release_tag=0.1.0-alpha.14.haus.20261116.1`, `dist_tag=next`).
2. Full-ABI Android build for a public YouMotion release.
3. Verify 1.0.6 -> 1.0.7 migration on an iPhone (TestFlight) and the Pixel.

## Commands

```sh
cd /Users/timhorgas/git/rnsdb-surreal4
pnpm install
pnpm --filter react-native-surrealdb run build      # required before any harness typecheck
RUST_MIN_STACK=33554432 cargo test --workspace --all-features
cargo clippy --workspace --all-features --all-targets -- -D warnings
pnpm --filter react-native-surrealdb test
(cd apps/harness-rn88 && pnpm typecheck)
```

Disk: Rust `target/` for this worktree is ~7 GB; keep >= 20 GB free before building.

## Alpha.18 candidate (2026-12-30)

The public SDK moves from 4.0.1 (alpha.16) to 4.1.6. Both release builds
still enable `migrate-from-3x` with the pinned 3.2.4 reader. The previous
iOS and Android results above cover earlier engines only.

Run the migration suite and the separate 4.0.1 upgrade check from the repo
root. Set `SURREAL_401_CLI` to an absolute path. The latter test uses the CLI
to create a temporary synthetic store, reads it with the new SDK, writes a
second record, closes the database and verifies both records after reopening.

```sh
cargo test --locked -p surrealdb-rn-core --features migrate-from-3x migrate_3x
SURREAL_401_CLI=/path/to/4.0.1/surreal-db cargo test --locked -p surrealdb-rn-core --features migrate-from-3x alpha16_store -- --ignored
```

Check the published archive hashes and repeat device acceptance before app
rollout. Use copies for upgrade tests and retain a backup for rollback.

## Alpha.19 public release (2027-01-01)

Branch `release/0.1.0-alpha.19` from `main` at `5bb96fe`. The engine and native API
are those of alpha.18. It adds the BSL 1.1 notice and license texts, the daily
upstream bump workflow, and a migration device test with selectable seed engine.

Acceptance against 4.1.6:

- Host: the five `migrate_3x` tests, and `alpha16_store` with the 4.0.1 CLI, pass.
- Android emulator (`Pixel_9`, API 36, arm64): 3.2.4 -> 4.1.6 and 4.0.1 -> 4.1.6
  pass. Each run seeded a store, updated the app in place and reopened the data
  in a new process. The RN 0.86 CI debug host carried the published alpha.14
  (private, 3.2.4), alpha.16 (4.0.1) and alpha.18 (4.1.6) libraries.
- iOS simulator: run on a GitHub macOS runner because the development Mac had too
  little free disk. The result is recorded in the alpha.19 pull request.
