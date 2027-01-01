import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  bump,
  compareStable,
  FILES,
  latestStable,
  nextPackageVersion,
  readPin,
} from "./bump-surrealdb.mjs";

const root = fileURLToPath(new URL("..", import.meta.url));
// The real files, so a reworded README or manifest fails here, not in the cron job.
const files = Object.fromEntries(
  Object.entries(FILES).map(([key, path]) => [
    key,
    readFileSync(join(root, path), "utf8"),
  ]),
);

test("picks the highest stable version, not the newest upload", () => {
  const versions = [
    { num: "3.3.5", yanked: false },
    { num: "4.10.0", yanked: false },
    { num: "4.9.9", yanked: false },
    { num: "4.11.0", yanked: true },
    { num: "5.0.0-beta.1", yanked: false },
  ];
  assert.equal(latestStable({ versions }), "4.10.0");
});

test("rejects unusable or hostile registry data", () => {
  assert.throws(() => latestStable({}), /no stable release/);
  for (const num of ['4.2.0"\nevil = "1', "4.2.0$(id)", "04.2.0", "4.2"]) {
    assert.throws(
      () => latestStable({ versions: [{ num, yanked: false }] }),
      /no stable release/,
    );
  }
  // A missing flag must not count as "not yanked".
  assert.throws(() => latestStable({ versions: [{ num: "9.9.9" }] }));
});

test("compares numerically", () => {
  assert.equal(compareStable("4.1.10", "4.1.9"), 1);
  assert.equal(compareStable("4.1.6", "4.1.6"), 0);
  assert.equal(compareStable("3.9.9", "4.0.0"), -1);
});

test("derives the next clean package version", () => {
  assert.equal(nextPackageVersion("0.1.0-alpha.19"), "0.1.0-alpha.20");
  assert.equal(
    nextPackageVersion("0.1.0-alpha.18.haus.20261230.1"),
    "0.1.0-alpha.19",
  );
  assert.equal(nextPackageVersion("0.1.0"), "0.1.1");
  assert.throws(() => nextPackageVersion("next"), /unsupported/);
});

test("bumps every file and leaves the 3.x reader pinned", () => {
  const { next, current, files: changed } = bump(files, "99.1.2");
  assert.equal(current, readPin(files.cargo));
  assert.equal(readPin(changed.cargo), "99.1.2");
  assert.match(changed.cargo, new RegExp(`^version = "${next}"$`, "m"));
  assert.equal(JSON.parse(changed.packageJson).version, next);
  assert.ok(changed.readme.includes(`| \`${next}\` | 99.1.2 | Yes |`));
  assert.ok(changed.packageReadme.includes("SurrealDB 99.1.2."));
  assert.ok(changed.changelog.startsWith(`## Unreleased\n\n## ${next}\n`));
  const reader = /^surrealdb(?:_core)?_v3 = .*$/gm;
  assert.deepEqual(changed.cargo.match(reader), files.cargo.match(reader));
  assert.equal(files.cargo.match(reader).length, 2);
});

test("refuses equal, older and prerelease targets", () => {
  for (const target of [readPin(files.cargo), "3.2.4", "99.0.0-rc.1"]) {
    assert.throws(() => bump(files, target));
  }
});

test("package, crate and compatibility table agree on the current release", () => {
  const { version } = JSON.parse(files.packageJson);
  assert.match(files.cargo, new RegExp(`^version = "${version}"$`, "m"));
  assert.ok(
    files.readme.includes(`| \`${version}\` | ${readPin(files.cargo)} |`),
  );
});
