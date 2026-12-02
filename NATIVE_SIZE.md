# Native size and Rust implementation decisions

Research and measurement date: 2026-07-13
Implementation update: 2026-07-24

## Outcome

The measured arm64-v8a Release APK fell from 80.46 MiB to 42.90 MiB. Against
the same stock React Native Test App baseline (18.59 MiB), the SurrealDB package
increment fell from 61.88 MiB to 24.31 MiB, a 60.7% reduction.

The optimized APK contains:

| Library                        | Uncompressed bytes in APK |   MiB |
| ------------------------------ | ------------------------: | ----: |
| `libsurrealdb_rn_core.so`      |                25,052,376 | 23.89 |
| `libreact-native-surrealdb.so` |                   402,800 |  0.38 |
| combined SurrealDB native code |                25,455,176 | 24.28 |

These figures predate the JavaScript/native transaction-handle addition and
remain the last pinned size baseline, not a measurement of the current branch.
Re-run the paired size benchmark before publishing a release or claiming that
the transaction bindings did not affect the packaged increment.

Run the paired measurement with:

```sh
pnpm --filter react-native-surrealdb run ubrn:android:size
pnpm --filter surrealdb-harness-rn86 run size:android:benchmark
```

The report records the stock baseline, exact native libraries, optimized
reference, commands, dates, and hard budgets in
`apps/harness-rn86/size-results/android/report.json`. Generated results are
ignored; the reference metadata remains in
`apps/harness-rn86/size-budget.json`.

## SurrealDB 4.0.1 size change (2026-11-25)

Stripped (`strip -x`) Release `libsurrealdb_rn_core.dylib` for
`aarch64-apple-ios`, built with the workspace release profile. That is the fully
linked Rust code an iOS app contains. gzip -9 approximates the compressed
App Store download.

| Variant | Stripped | gzip -9 |
| --- | ---: | ---: |
| SurrealDB 3.2.4 (`main` @ `020269a`) | 15.63 MiB | 7.83 MiB |
| SurrealDB 4.0.1 (default) | 24.35 MiB | 12.78 MiB |
| 4.0.1 + `migrate-from-3x` | 32.66 MiB | 17.17 MiB |

About 8.7 MiB (+56%) comes from SurrealDB 4.0.1 itself. Its core enables
lindera, egg, surrealdb-diskann and the object_store/reqwest stack, and Cargo
features cannot turn them off. The 3.x reader adds another 8.3 MiB, so it is
opt-in (`packages/react-native-surrealdb/scripts/with-migrate-from-3x.sh`). The
Android budget in `apps/harness-rn86/size-budget.json` was raised to 40 MiB, then to 48 MiB (see below).

Reproduce:

```sh
IPHONEOS_DEPLOYMENT_TARGET=15.1 cargo build --release -p surrealdb-rn-core --target aarch64-apple-ios
strip -x target/aarch64-apple-ios/release/libsurrealdb_rn_core.dylib
```

## Android budget raised to 48 MiB (2026-12-02)

Release binaries now include `migrate-from-3x`. The released
`0.1.0-alpha.16.haus.20261202.1` `arm64-v8a/libsurrealdb_rn_core.so` is
46,182,040 bytes (44.04 MiB); `x86_64` is 59,489,960 bytes. Archives:
Android 42,973,555 bytes (alpha.14: 32,814,864), iOS 89,018,625 bytes
(alpha.14: 66,785,695). The owner chose to raise `maxSurrealNativeBytes` in
`apps/harness-rn86/size-budget.json` to 50,331,648 (48 MiB) instead of
dropping the migration. The earlier 40 MiB budget predates it.

## Changes retained

- Rust Release builds use `opt-level = "z"`, fat LTO, and one codegen unit.
- Android uses the shared-library path already supported by
  `uniffi-bindgen-react-native`; the Rust core remains a `cdylib` and the small
  React Native JSI adapter links to it.
- Rust artifacts retain symbols because the UniFFI generator reads the native
  library to generate bindings. Android strips the final app libraries.
- SurrealDB session state uses an async `RwLock`: queries briefly take the read
  side to clone the SDK handle, while sign-in, authentication, invalidation, and
  namespace/database changes take the write side across the mutation. This
  prevents concurrent session mutations from overwriting each other without
  blocking unrelated query clones on a synchronous mutex.
- Native transactions use an owned Rust SDK transaction behind an async mutex.
  JavaScript calls execute individually under its transaction ID; commit and
  cancel consume that transaction once, and database close cancels registered
  open transaction handles.

## Changes deliberately not retained

- `panic = "abort"` can reduce code size further, but it would turn a recoverable
  Rust panic at the FFI boundary into a process abort. That is the wrong default
  for a database SDK until crash behavior is measured and explicitly accepted.
- Dynamic iOS frameworks are not enabled yet. The current
  `uniffi-bindgen-react-native` iOS builder selects static `.a` files and creates
  an XCFramework with `xcodebuild -create-xcframework`; unlike its Android path,
  it has no shared-library option. Shipping a dynamic iOS framework therefore
  requires generator work plus rpath, code-signing, CocoaPods embedding, device,
  and simulator tests. The linked dylib guide is a useful prototype, but this
  should not be smuggled into the package as unmaintained custom glue.
- A blanket replacement of every `Mutex` with `RwLock` would be incorrect.
  Live-query resource teardown is write-only and remains a mutex; only the SDK
  session handle benefits from concurrent reads.

## Sources

- [Rust Noobie Best Practices](https://ospfranco.com/rust-tips-from-a-noob/)
- [Complete guide to Rust dylibs in iOS and Android](https://ospfranco.com/complete-guide-to-dylibs-in-ios-and-android/)
- [`uniffi-bindgen-react-native` configuration reference](https://github.com/jhugman/uniffi-bindgen-react-native)
- [SurrealDB 3.0 benchmark report](https://surrealdb.com/blog/surrealdb-3-0-benchmarks-a-new-foundation-for-performance)
- [SurrealDB crud-bench](https://github.com/surrealdb/crud-bench)
