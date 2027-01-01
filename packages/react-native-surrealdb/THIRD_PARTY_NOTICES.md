# Third-party notices

This package contains generated integration code and depends on third-party
software. Those projects remain under their own licenses; the package's MIT
license applies only to the original `react-native-surrealdb` code.

## Embedded SurrealDB engine (Business Source License 1.1)

The native iOS and Android libraries contain the SurrealDB 4.x engine: the
`surrealdb` and `surrealdb-core` crates and their companion `surrealdb-*` crates
published by SurrealDB Ltd. Release binaries also contain the SurrealDB 3.2.4
engine, which is used only to read 3.x stores during migration.

SurrealDB is (c) SurrealDB Limited and licensed under the **Business Source
License 1.1 (BSL 1.1)**, which is not an open source license. The MIT license of
this project does not apply to it. Complete license texts:

- [`LICENSE-SURREALDB-BSL-1.1`](./LICENSE-SURREALDB-BSL-1.1) for the
  embedded 4.x engine; and
- [`LICENSE-SURREALDB-3X-READER-BSL-1.1`](./LICENSE-SURREALDB-3X-READER-BSL-1.1)
  for the 3.2.4 migration reader.

Its Additional Use Grant permits production use, provided that you **do not use
SurrealDB as a Database Service**. The license defines that as any product,
service, platform, or commercial offering in which SurrealDB provides database
functionality to third parties, other than your direct employees or contractors
working on your behalf, that enables those third parties to create, manage, or
control schemas or tables. Other uses need a commercial license from SurrealDB
Ltd.; see <https://surrealdb.com/legal>.

Each SurrealDB version changes to the Apache License 2.0 on the Change Date
stated in its license text, or four years after that version was first publicly
distributed, whichever comes first. This summary is not legal advice; the license
texts govern.

## UniFFI and the React Native generator

The TypeScript, C++, Objective-C++, Kotlin, Gradle, CMake, manifest, and podspec
files marked with a generated attribution banner were produced by
[`uniffi-bindgen-react-native`](https://github.com/jhugman/uniffi-bindgen-react-native)
version 0.31.0-3. The project is led by James Hugman and identifies Filament,
Mozilla, and LiveKit as collaborators or funders. It is licensed under the
[Mozilla Public License 2.0](https://github.com/jhugman/uniffi-bindgen-react-native/blob/main/LICENSE).

`uniffi-bindgen-react-native` builds on
[Mozilla UniFFI](https://github.com/mozilla/uniffi-rs), the original
multi-language Rust bindings generator. UniFFI is also licensed under the
[Mozilla Public License 2.0](https://github.com/mozilla/uniffi-rs/blob/main/LICENSE).

Thank you to James Hugman, the UniFFI maintainers and contributors, and the
Filament, Mozilla, and LiveKit teams for making this bridge possible.

## Runtime and native dependencies

The native libraries include `surrealdb-sync-client` and
`surrealdb-sync-protocol`, deliberately copied from the private canonical
`thorgas/surrealdb-sync-engine.dev` repository as recorded in
`crates/SYNC_RUNTIME_ORIGIN.md` in the SDK source tree. Both crates declare
`Apache-2.0`; their canonical license notice states Copyright 2026 Tim Horgas.
The package retains the full Apache License 2.0 terms in
[`LICENSE-APACHE-2.0`](./LICENSE-APACHE-2.0). This attribution does not change the
MIT license of the original wrapper code or the UniFFI generator notices above.

The published package also includes or links software from the SurrealDB Rust
SDK, React Native, Hermes, and their transitive dependency trees. Refer to the
exact release's `Cargo.lock`, `package.json`, and bundled artifacts for the
versions in use, and to each dependency's distribution for its governing
license and notices.
