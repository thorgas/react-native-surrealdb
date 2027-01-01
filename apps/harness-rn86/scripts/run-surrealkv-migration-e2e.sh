#!/usr/bin/env bash
set -euo pipefail

HARNESS_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd -- "$HARNESS_DIR/../.." && pwd)"
PACKAGE_ROOT="$REPOSITORY_ROOT/packages/react-native-surrealdb"
PLATFORM="${1:-}"
SEED_VERSION="${2:-3.2.4}"
CURRENT_VERSION="$(sed -nE 's/^surrealdb = \{ version = "=([^"]+)".*/\1/p' \
  "$REPOSITORY_ROOT/crates/surrealdb-rn-core/Cargo.toml")"
PNPM="${PNPM_BIN:-$(command -v pnpm || true)}"
TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/surrealdb-rn-migration.XXXXXX")"
SEED_WORKTREE="$TEMP_ROOT/seed-$SEED_VERSION"
CURRENT_ARTIFACT_INSTALLED=1
IOS_BUNDLE_ID="org.reactjs.native.example.SurrealDbHarnessRN86"
ANDROID_APP_ID="com.surrealdbharness.rn86"

usage() {
  echo "Usage: $0 <android|ios> [3.2.4|4.0.1]" >&2
}

# Prebuilt native libraries can replace the slow Rust builds. Each variable names
# a directory laid out like packages/react-native-surrealdb, for example one
# unpacked from a GitHub release's native archives:
#   SURREALDB_SEED_NATIVE_ROOT     libraries of the seed engine
#   SURREALDB_CURRENT_NATIVE_ROOT  current libraries, built with migrate-from-3x
SEED_NATIVE_ROOT="${SURREALDB_SEED_NATIVE_ROOT:-}"
CURRENT_NATIVE_ROOT="${SURREALDB_CURRENT_NATIVE_ROOT:-}"

# SURREALDB_ANDROID_ARM64_ONLY=1 builds only arm64-v8a (phones, Apple Silicon
# emulators): half the Rust build time and disk.
ubrn_script() {
  if [[ "$1" == android && "${SURREALDB_ANDROID_ARM64_ONLY:-0}" == 1 ]]; then
    echo "ubrn:android:size"
  else
    echo "ubrn:$1"
  fi
}

if [[ "${SURREALDB_ANDROID_ARM64_ONLY:-0}" == 1 ]]; then
  # Gradle must then skip the x86_64 slice too.
  export ORG_GRADLE_PROJECT_reactNativeArchitectures=arm64-v8a
fi

build_native() {
  local repository="$1"
  local platform="$2"
  (
    cd "$repository"
    "$PNPM" --filter react-native-surrealdb run "$(ubrn_script "$platform")"
  )
}

replace_artifact() {
  local source_root="$1"
  case "$PLATFORM" in
    ios)
      rm -rf -- "$PACKAGE_ROOT/SurrealDbRnFramework.xcframework"
      cp -R "$source_root/SurrealDbRnFramework.xcframework" \
        "$PACKAGE_ROOT/SurrealDbRnFramework.xcframework"
      ;;
    android)
      rm -rf -- "$PACKAGE_ROOT/android/src/main/jniLibs"
      cp -R "$source_root/android/src/main/jniLibs" \
        "$PACKAGE_ROOT/android/src/main/jniLibs"
      ;;
  esac
}

install_host() {
  case "$PLATFORM" in
    ios)
      (
        cd "$HARNESS_DIR"
        "$PNPM" run prepare:ios
        if [[ -n "${SURREALDB_IOS_UDID:-}" ]]; then
          # Build and install directly: Xcode 27 ships no Simulator.app, which
          # `react-native run-ios` (CLI 20.1) still tries to open.
          local derived="$TEMP_ROOT/ios-derived-data"
          xcrun simctl boot "$SURREALDB_IOS_UDID" >/dev/null 2>&1 || true
          xcodebuild -workspace ios/SurrealDbHarnessRN86.xcworkspace \
            -scheme SurrealDbHarness -configuration Debug \
            -destination "id=$SURREALDB_IOS_UDID" \
            -derivedDataPath "$derived" -quiet \
            COMPILER_INDEX_STORE_ENABLE=NO build
          xcrun simctl install "$SURREALDB_IOS_UDID" \
            "$derived/Build/Products/Debug-iphonesimulator/ReactTestApp.app"
        else
          "$PNPM" exec react-native run-ios \
            --scheme SurrealDbHarness \
            --simulator "${SURREALDB_IOS_SIMULATOR:-iPhone 17 Pro (26.1)}" \
            --no-packager
        fi
      )
      ;;
    android)
      (
        cd "$HARNESS_DIR"
        "$PNPM" exec react-native run-android \
          --appId com.surrealdbharness.rn86 \
          ${ANDROID_SERIAL:+--deviceId "$ANDROID_SERIAL"} \
          --no-packager
      )
      ;;
  esac
}

run_phase() {
  local pattern="$1"
  (
    cd "$HARNESS_DIR"
    "$PNPM" exec react-native-harness \
      --harnessRunner "${SURREALDB_HARNESS_RUNNER:-$PLATFORM}" \
      --testPathPatterns "$pattern"
  )
}

clear_previous_app_data() {
  case "$PLATFORM" in
    ios)
      # simctl needs a UDID or an unambiguous name; prefer SURREALDB_IOS_UDID.
      local simulator="${SURREALDB_IOS_UDID:-${SURREALDB_IOS_SIMULATOR:-iPhone 17 Pro}}"
      xcrun simctl boot "$simulator" >/dev/null 2>&1 || true
      xcrun simctl bootstatus "$simulator" -b
      xcrun simctl uninstall "$simulator" "$IOS_BUNDLE_ID" >/dev/null 2>&1 || true
      ;;
    android)
      adb wait-for-device
      adb shell pm clear "$ANDROID_APP_ID" >/dev/null 2>&1 || true
      ;;
  esac
}

# Fails unless the library embeds the expected engine, so a wrong prebuilt or
# stale artifact cannot produce a false pass.
assert_engine() {
  local version="$1"
  local library
  case "$PLATFORM" in
    ios) library="$PACKAGE_ROOT/SurrealDbRnFramework.xcframework/ios-arm64-simulator/libsurrealdb_rn_core.a" ;;
    android) library="$PACKAGE_ROOT/android/src/main/jniLibs/arm64-v8a/libsurrealdb_rn_core.so" ;;
  esac
  if ! LC_ALL=C grep -aFq "surrealdb-core-$version/" "$library"; then
    echo "$library does not embed SurrealDB $version." >&2
    exit 1
  fi
  # Current builds also embed the 3.2.4 reader, so a seed must not hold both.
  if [[ "$version" != "$CURRENT_VERSION" ]] && \
    LC_ALL=C grep -aFq "surrealdb-core-$CURRENT_VERSION/" "$library"; then
    echo "$library embeds the current engine; it cannot seed $version data." >&2
    exit 1
  fi
}

install_current_native() {
  if [[ -n "$CURRENT_NATIVE_ROOT" ]]; then
    replace_artifact "$CURRENT_NATIVE_ROOT"
  else
    (
      cd "$REPOSITORY_ROOT"
      bash packages/react-native-surrealdb/scripts/with-migrate-from-3x.sh \
        "$PNPM" --filter react-native-surrealdb run "$(ubrn_script "$PLATFORM")"
    )
  fi
}

restore_current_artifact() {
  if (( CURRENT_ARTIFACT_INSTALLED == 0 )); then
    echo "Restoring the current SurrealDB $CURRENT_VERSION native artifact after an interrupted run..." >&2
    install_current_native || \
      echo "Failed to restore the current native artifact; rebuild ubrn:$PLATFORM manually." >&2
  fi
}

cleanup() {
  restore_current_artifact
  git -C "$REPOSITORY_ROOT" worktree remove --force "$SEED_WORKTREE" >/dev/null 2>&1 || true
  rm -rf -- "$TEMP_ROOT/ios-derived-data"
  rmdir "$TEMP_ROOT" >/dev/null 2>&1 || true
}

trap cleanup EXIT

if [[ "$PLATFORM" != "android" && "$PLATFORM" != "ios" ]]; then
  usage
  exit 2
fi
case "$SEED_VERSION" in
  # 3.x stores go through the migrate-from-3x export/import path.
  3.2.4) SEED_REVISION="020269a" ;;
  # 4.0.1 stores (alpha.14 to alpha.16) are opened in place.
  4.0.1) SEED_REVISION="ee8027d" ;;
  *)
    usage
    exit 2
    ;;
esac
if [[ -z "$PNPM" || ! -x "$PNPM" ]]; then
  echo "pnpm is unavailable; use the repository-pinned package manager." >&2
  exit 1
fi
NODE_MAJOR="$(node -p 'Number(process.versions.node.split(".")[0])')"
if (( NODE_MAJOR < 20 || NODE_MAJOR >= 23 )); then
  echo "Node $(node --version) is unsupported; run this command with Node 22.22.0 from .node-version." >&2
  exit 1
fi
if [[ ! -d "$REPOSITORY_ROOT/node_modules" ]]; then
  echo "Run pnpm install --frozen-lockfile from $REPOSITORY_ROOT first." >&2
  exit 1
fi
if [[ -z "$CURRENT_VERSION" ]]; then
  echo "Cannot read the exact SurrealDB pin from crates/surrealdb-rn-core/Cargo.toml." >&2
  exit 1
fi

if [[ -z "$SEED_NATIVE_ROOT" ]]; then
  git -C "$REPOSITORY_ROOT" cat-file -e "$SEED_REVISION^{commit}"
  if ! git -C "$REPOSITORY_ROOT" show \
    "$SEED_REVISION:crates/surrealdb-rn-core/Cargo.toml" | \
    grep -Fq "surrealdb = { version = \"=$SEED_VERSION\""; then
    echo "Pinned seed revision no longer proves SurrealDB $SEED_VERSION." >&2
    exit 1
  fi
  git -C "$REPOSITORY_ROOT" worktree add --detach "$SEED_WORKTREE" "$SEED_REVISION"
  (
    cd "$SEED_WORKTREE"
    "$PNPM" install --frozen-lockfile
  )
  echo "Building the pinned SurrealDB $SEED_VERSION seed artifact for $PLATFORM..."
  build_native "$SEED_WORKTREE" "$PLATFORM"
  # The seed library is copied below; its Rust build folder is not needed.
  rm -rf -- "$SEED_WORKTREE/target"
  SEED_NATIVE_ROOT="$SEED_WORKTREE/packages/react-native-surrealdb"
fi
CURRENT_ARTIFACT_INSTALLED=0
replace_artifact "$SEED_NATIVE_ROOT"
assert_engine "$SEED_VERSION"
clear_previous_app_data
install_host
run_phase surrealkv-seed

echo "Replacing the native runtime with SurrealDB $CURRENT_VERSION without clearing app data..."
install_current_native
assert_engine "$CURRENT_VERSION"
CURRENT_ARTIFACT_INSTALLED=1
install_host
run_phase surrealkv-restart

echo "PASS SurrealDB $SEED_VERSION seed -> $CURRENT_VERSION reopen on $PLATFORM"
