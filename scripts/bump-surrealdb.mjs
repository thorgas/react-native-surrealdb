#!/usr/bin/env node
// Bumps the embedded SurrealDB engine to the newest stable crates.io release.
// Used by .github/workflows/upstream-surrealdb-bump.yml; also runs locally.
//
//   node scripts/bump-surrealdb.mjs check          compare the pin with crates.io
//   node scripts/bump-surrealdb.mjs apply <x.y.z>  edit the manifests and docs
//
// `check` prints `key=value` lines for $GITHUB_OUTPUT. `apply` does not touch
// Cargo.lock; run `cargo update --workspace` afterwards.

import { readFileSync, realpathSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const CRATE_URL = "https://crates.io/api/v1/crates/surrealdb";
const STABLE = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;
const PIN = /^(surrealdb = \{ version = "=)([^"]+)(")/m;

export const FILES = {
  cargo: "crates/surrealdb-rn-core/Cargo.toml",
  packageJson: "packages/react-native-surrealdb/package.json",
  readme: "README.md",
  packageReadme: "packages/react-native-surrealdb/README.md",
  changelog: "packages/react-native-surrealdb/CHANGELOG.md",
};

export function compareStable(left, right) {
  const a = STABLE.exec(left);
  const b = STABLE.exec(right);
  if (!a || !b) throw new Error(`not a stable version: ${a ? right : left}`);
  for (let part = 1; part <= 3; part += 1) {
    const difference = Number(a[part]) - Number(b[part]);
    if (difference !== 0) return Math.sign(difference);
  }
  return 0;
}

/** Highest version that is neither yanked nor a prerelease. Publish order is
 *  ignored: 3.x patches are released after 4.x versions. */
export function latestStable(response) {
  const stable = (response?.versions ?? [])
    .filter(({ num, yanked }) => yanked === false && STABLE.test(num))
    .map(({ num }) => num)
    .sort(compareStable);
  if (stable.length === 0) throw new Error("crates.io returned no stable release");
  return stable.at(-1);
}

export function readPin(cargoToml) {
  const version = PIN.exec(cargoToml)?.[2];
  if (!version || !STABLE.test(version)) {
    throw new Error(`no exact stable surrealdb pin in ${FILES.cargo}`);
  }
  return version;
}

/** Next clean SemVer version: 0.1.0-alpha.19 -> 0.1.0-alpha.20, 0.1.0 -> 0.1.1.
 *  Private suffixes such as `.haus.20261230.1` are dropped. */
export function nextPackageVersion(version) {
  const prerelease = /^(\d+\.\d+\.\d+)-([a-z]+)\.(\d+)(?:\..+)?$/.exec(version);
  if (prerelease) {
    const [, core, channel, number] = prerelease;
    return `${core}-${channel}.${Number(number) + 1}`;
  }
  const stable = STABLE.exec(version);
  if (!stable) throw new Error(`unsupported package version ${version}`);
  return `${stable[1]}.${stable[2]}.${Number(stable[3]) + 1}`;
}

function replaceOnce(text, pattern, replacement, description) {
  if (!pattern.test(text)) throw new Error(`cannot find ${description}`);
  return text.replace(pattern, replacement);
}

/** Returns the new content of every file; throws before anything is written. */
export function bump(files, target) {
  const current = readPin(files.cargo);
  if (compareStable(target, current) <= 0) {
    throw new Error(`SurrealDB ${target} is not newer than the pinned ${current}`);
  }
  const packageVersion = JSON.parse(files.packageJson).version;
  const next = nextPackageVersion(packageVersion);
  const cargo = replaceOnce(
    replaceOnce(
      files.cargo,
      PIN,
      (_, before, _version, after) => `${before}${target}${after}`,
      `the surrealdb pin in ${FILES.cargo}`,
    ),
    /^version = "[^"]+"/m,
    `version = "${next}"`,
    `the crate version in ${FILES.cargo}`,
  );
  return {
    current,
    next,
    files: {
      cargo,
      packageJson: replaceOnce(
        files.packageJson,
        /^ {2}"version": "[^"]+"/m,
        `  "version": "${next}"`,
        `the version in ${FILES.packageJson}`,
      ),
      readme: replaceOnce(
        files.readme,
        /(<!-- surrealdb-compatibility -->\n\n\|[^\n]+\|\n\|[-| ]+\|\n)/,
        (header) => `${header}| \`${next}\` | ${target} | Yes |\n`,
        `the compatibility table in ${FILES.readme}`,
      ),
      packageReadme: replaceOnce(
        files.packageReadme,
        /The embedded engine is SurrealDB \d+\.\d+\.\d+\./,
        `The embedded engine is SurrealDB ${target}.`,
        `the engine version in ${FILES.packageReadme}`,
      ),
      changelog: replaceOnce(
        files.changelog,
        /^## Unreleased\n/,
        `## Unreleased\n\n## ${next}\n\n- Upgrade the embedded engine from SurrealDB ${current} to ${target}. Rebuild the\n  native app for this release and back up existing stores before upgrading.\n`,
        `the Unreleased heading in ${FILES.changelog}`,
      ),
    },
  };
}

async function main([command, target], root) {
  if (command === "check") {
    const response = await fetch(CRATE_URL, {
      headers: { "User-Agent": "surrealdb-version-check" },
      signal: AbortSignal.timeout(30_000),
    });
    if (!response.ok) throw new Error(`crates.io answered ${response.status}`);
    const latest = latestStable(await response.json());
    const current = readPin(readFileSync(join(root, FILES.cargo), "utf8"));
    console.log(`current=${current}`);
    console.log(`latest=${latest}`);
    console.log(`newer=${compareStable(latest, current) > 0}`);
  } else if (command === "apply" && target) {
    const input = Object.fromEntries(
      Object.entries(FILES).map(([key, path]) => [
        key,
        readFileSync(join(root, path), "utf8"),
      ]),
    );
    const result = bump(input, target);
    for (const [key, path] of Object.entries(FILES)) {
      writeFileSync(join(root, path), result.files[key]);
    }
    console.log(`version=${result.next}`);
  } else {
    throw new Error("usage: bump-surrealdb.mjs check | apply <x.y.z>");
  }
}

if (
  process.argv[1] &&
  realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))
) {
  main(process.argv.slice(2), process.cwd()).catch((error) => {
    console.error(`bump-surrealdb: ${error.message}`);
    process.exit(1);
  });
}
