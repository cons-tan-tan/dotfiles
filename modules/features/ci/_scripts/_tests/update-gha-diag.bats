#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  BASH_BIN=$(command -v bash)
  REPO_ROOT="$BATS_TEST_TMPDIR/repository"
  MOCK_BIN="$BATS_TEST_TMPDIR/bin"
  UPDATE_SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/ci/_scripts/update-gha-diag.sh"
  FEATURE_EXTRACTOR="$DOTFILES_TEST_REPO_ROOT/modules/features/ci/_scripts/extract-gha-diag-experimental-features.mjs"
  LICENSE_GENERATOR="$DOTFILES_TEST_REPO_ROOT/modules/features/ci/_scripts/generate-gha-diag-node-licenses.mjs"
  mkdir -p "$REPO_ROOT" "$MOCK_BIN"

  write_bash_stub "$MOCK_BIN/git" <<EOF
printf '%s\n' '$REPO_ROOT'
EOF
}

make_license_fixture() {
  LICENSE_SOURCE="$BATS_TEST_TMPDIR/source"
  LICENSE_BUNDLE="$BATS_TEST_TMPDIR/bundle.cjs"
  LICENSE_REBUILT_BUNDLE="$BATS_TEST_TMPDIR/rebuilt-bundle.cjs"
  LICENSE_METAFILE="$BATS_TEST_TMPDIR/metafile.json"
  LICENSE_REVISION=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
  local dependency="$LICENSE_SOURCE/node_modules/example"
  local nested="$LICENSE_SOURCE/languageserver/node_modules/outer/node_modules/nested"
  mkdir -p \
    "$LICENSE_SOURCE/.git" \
    "$LICENSE_SOURCE/expressions/dist" \
    "$LICENSE_SOURCE/languageserver/src" \
    "$LICENSE_SOURCE/languageservice/dist" \
    "$LICENSE_SOURCE/workflow-parser/dist" \
    "$dependency" \
    "$nested"
  printf '%s\n' "$LICENSE_REVISION" >"$LICENSE_SOURCE/.git/HEAD"
  printf '%s\n' 'MIT License' >"$LICENSE_SOURCE/LICENSE"

  cat >"$LICENSE_SOURCE/expressions/package.json" <<'JSON'
{ "name": "@actions/expressions", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" } }
JSON
  cat >"$LICENSE_SOURCE/languageserver/package.json" <<'JSON'
{ "name": "@actions/languageserver", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" } }
JSON
  cat >"$LICENSE_SOURCE/languageservice/package.json" <<'JSON'
{ "name": "@actions/languageservice", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" } }
JSON
  cat >"$LICENSE_SOURCE/workflow-parser/package.json" <<'JSON'
{ "name": "@actions/workflow-parser", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" } }
JSON

  cat >"$LICENSE_SOURCE/package-lock.json" <<'JSON'
{
  "packages": {
    "expressions": {
      "name": "@actions/expressions", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" }
    },
    "languageserver": {
      "name": "@actions/languageserver", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" }
    },
    "languageservice": {
      "name": "@actions/languageservice", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" }
    },
    "workflow-parser": {
      "name": "@actions/workflow-parser", "version": "1.2.3", "license": "MIT", "engines": { "node": ">= 20" }
    },
    "node_modules/@actions/expressions": { "resolved": "expressions", "link": true },
    "node_modules/@actions/languageservice": { "resolved": "languageservice", "link": true },
    "node_modules/@actions/workflow-parser": { "resolved": "workflow-parser", "link": true },
    "node_modules/esbuild": {
      "version": "0.27.1",
      "resolved": "https://registry.npmjs.org/esbuild/-/esbuild-0.27.1.tgz",
      "integrity": "sha512-esbuild"
    },
    "node_modules/example": {
      "version": "1.2.3",
      "resolved": "https://registry.npmjs.org/example/-/example-1.2.3.tgz",
      "integrity": "sha512-example"
    },
    "languageserver/node_modules/outer/node_modules/nested": {
      "version": "4.5.6",
      "resolved": "https://registry.npmjs.org/nested/-/nested-4.5.6.tgz",
      "integrity": "sha512-nested"
    }
  }
}
JSON
  cat >"$dependency/package.json" <<'JSON'
{ "name": "example", "version": "1.2.3", "license": "MIT" }
JSON
  cat >"$dependency/LICENSE" <<'TEXT'
MIT License
Copyright Example Authors
TEXT
  cat >"$dependency/thirdpartynotices.txt" <<'TEXT'
NOTICES AND INFORMATION
Example embedded notice
TEXT
  cat >"$nested/package.json" <<'JSON'
{ "name": "nested", "version": "4.5.6", "license": "ISC" }
JSON
  cat >"$nested/LICENSE" <<'TEXT'
ISC License
Copyright Nested Authors
TEXT
  printf '%s\n' 'module.exports = {};' >"$dependency/index.js"
  printf '%s\n' 'module.exports = {};' >"$nested/index.js"
  printf '%s\n' 'export {};' >"$LICENSE_SOURCE/languageserver/src/index.ts"
  cat >"$LICENSE_BUNDLE" <<'JS'
// ../node_modules/example/index.js
// node_modules/outer/node_modules/nested/index.js
module.exports = {};
JS
  cp "$LICENSE_BUNDLE" "$LICENSE_REBUILT_BUNDLE"
  cat >"$LICENSE_METAFILE" <<'JSON'
{
  "outputs": {
    "dist/cli.bundle.cjs": {
      "imports": [{ "path": "node:fs", "kind": "require-call", "external": true }],
      "entryPoint": "src/index.ts",
      "inputs": {
        "src/index.ts": { "bytesInOutput": 1 },
        "../node_modules/example/index.js": { "bytesInOutput": 10 },
        "node_modules/outer/node_modules/nested/index.js": { "bytesInOutput": 20 }
      },
      "bytes": 100
    }
  }
}
JSON
}

run_license_generator() {
  run node "$LICENSE_GENERATOR" \
    "$LICENSE_SOURCE" \
    "$LICENSE_BUNDLE" \
    "$LICENSE_REBUILT_BUNDLE" \
    "$LICENSE_METAFILE" \
    "$BATS_TEST_TMPDIR/LICENSE-THIRD-PARTY" \
    "$BATS_TEST_TMPDIR/inventory.json"
}

@test "license generator records exact metafile packages and notices" {
  make_license_fixture

  run_license_generator

  [ "$status" -eq 0 ]
  grep -Fq 'Package: example@1.2.3' "$BATS_TEST_TMPDIR/LICENSE-THIRD-PARTY"
  grep -Fq 'Package: nested@4.5.6' "$BATS_TEST_TMPDIR/LICENSE-THIRD-PARTY"
  grep -Fq 'NOTICES AND INFORMATION' "$BATS_TEST_TMPDIR/LICENSE-THIRD-PARTY"
  jq -e --arg revision "$LICENSE_REVISION" '
    .schemaVersion == "gha-diag-node-licenses-v2"
    and .upstreamRevision == $revision
    and .reproduction.byteForByte == true
    and [.packages[] | [.name, .version, .lockPath, .inputCount, .bytesInOutput]] == [
      ["example", "1.2.3", "node_modules/example", 1, 10],
      ["nested", "4.5.6", "languageserver/node_modules/outer/node_modules/nested", 1, 20]
    ]
  ' "$BATS_TEST_TMPDIR/inventory.json"
}

@test "license generator rejects a different bundle path with the same package count" {
  make_license_fixture
  printf '%s\n' '// node_modules/example/index.js' \
    '// node_modules/outer/node_modules/nested/index.js' >"$LICENSE_BUNDLE"
  cp "$LICENSE_BUNDLE" "$LICENSE_REBUILT_BUNDLE"

  run_license_generator

  [ "$status" -ne 0 ]
  [[ "$output" == *"metafile and bundled source comments disagree"* ]]
}

@test "license generator rejects duplicate versions from different lock paths" {
  make_license_fixture
  local lock="$LICENSE_SOURCE/package-lock.json"
  cp -R "$LICENSE_SOURCE/node_modules/example" "$LICENSE_SOURCE/languageserver/node_modules/"
  jq '.packages["languageserver/node_modules/example"] = .packages["node_modules/example"]' \
    "$lock" >"$lock.tmp"
  mv "$lock.tmp" "$lock"
  jq '.outputs["dist/cli.bundle.cjs"].inputs["node_modules/example/index.js"] = {bytesInOutput: 10}' \
    "$LICENSE_METAFILE" >"$LICENSE_METAFILE.tmp"
  mv "$LICENSE_METAFILE.tmp" "$LICENSE_METAFILE"
  printf '%s\n' '// node_modules/example/index.js' >>"$LICENSE_BUNDLE"
  cp "$LICENSE_BUNDLE" "$LICENSE_REBUILT_BUNDLE"

  run_license_generator

  [ "$status" -ne 0 ]
  [[ "$output" == *"inconsistent duplicate package metadata: example@1.2.3"* ]]
}

@test "license generator rejects a license outside the reviewed set" {
  make_license_fixture
  jq '.license = "GPL-3.0-only"' \
    "$LICENSE_SOURCE/node_modules/example/package.json" \
    >"$BATS_TEST_TMPDIR/package.json"
  mv "$BATS_TEST_TMPDIR/package.json" \
    "$LICENSE_SOURCE/node_modules/example/package.json"

  run_license_generator

  [ "$status" -ne 0 ]
  [[ "$output" == *"unreviewed license"* ]]
}

@test "license generator rejects missing license notices" {
  make_license_fixture
  rm "$LICENSE_SOURCE/node_modules/example/LICENSE"
  rm "$LICENSE_SOURCE/node_modules/example/thirdpartynotices.txt"

  run_license_generator

  [ "$status" -ne 0 ]
  [[ "$output" == *"has no LICENSE, COPYING, or NOTICE"* ]]
}

@test "license generator rejects a bundle input linked outside the source tree" {
  make_license_fixture
  local input="$LICENSE_SOURCE/node_modules/example/index.js"
  mv "$input" "$BATS_TEST_TMPDIR/outside.js"
  ln -s "$BATS_TEST_TMPDIR/outside.js" "$input"

  run_license_generator

  [ "$status" -ne 0 ]
  [[ "$output" == *"bundle input resolves outside source tree: ../node_modules/example/index.js"* ]]
}

@test "license generator rejects a bundle reproduction mismatch" {
  make_license_fixture
  printf '%s\n' '// changed' >>"$LICENSE_REBUILT_BUNDLE"

  run_license_generator

  [ "$status" -ne 0 ]
  [[ "$output" == *"does not byte-for-byte match"* ]]
}

make_update_fixture() {
  PACKAGE_DIR="$REPO_ROOT/modules/features/ci/_packages/gha-diag"
  VENDOR_DIR="$PACKAGE_DIR/vendor"
  SERVER_PIN="$PACKAGE_DIR/language-server.json"
  VENDOR_FILES=(
    "$VENDOR_DIR/cli.bundle.cjs"
    "$VENDOR_DIR/LICENSE"
    "$VENDOR_DIR/LICENSE-THIRD-PARTY"
    "$VENDOR_DIR/third-party-licenses.json"
  )
  TEST_VERSION=1.2.4
  TEST_GIT_HEAD=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
  SOURCE_FIXTURE="$BATS_TEST_TMPDIR/update-source"
  TOOL_FIXTURE="$BATS_TEST_TMPDIR/update-tool"
  METADATA_FIXTURE="$BATS_TEST_TMPDIR/update-metadata"
  FIXTURE_BUNDLE="$BATS_TEST_TMPDIR/published-cli.bundle.cjs"
  FIXTURE_METAFILE="$BATS_TEST_TMPDIR/update-metafile.json"
  ARCHIVE="$BATS_TEST_TMPDIR/languageserver.tgz"
  local archive_root="$BATS_TEST_TMPDIR/archive"
  local platform
  local platform_os
  local platform_cpu
  platform=$(node -p 'process.platform + "-" + process.arch')
  platform_os=${platform%-*}
  platform_cpu=${platform#*-}
  [[ "$platform" == @(darwin-arm64|darwin-x64|linux-arm64|linux-x64) ]]

  mkdir -p \
    "$SOURCE_FIXTURE/.git" \
    "$SOURCE_FIXTURE/expressions" \
    "$SOURCE_FIXTURE/languageserver/src" \
    "$SOURCE_FIXTURE/languageservice" \
    "$SOURCE_FIXTURE/node_modules/example" \
    "$SOURCE_FIXTURE/workflow-parser" \
    "$TOOL_FIXTURE/node_modules/@actions/languageserver/dist" \
    "$TOOL_FIXTURE/node_modules/esbuild/bin" \
    "$METADATA_FIXTURE" \
    "$archive_root/package/dist" \
    "$REPO_ROOT/modules/features/ci/_scripts" \
    "$VENDOR_DIR"
  cp "$FEATURE_EXTRACTOR" \
    "$REPO_ROOT/modules/features/ci/_scripts/extract-gha-diag-experimental-features.mjs"
  cp "$LICENSE_GENERATOR" \
    "$REPO_ROOT/modules/features/ci/_scripts/generate-gha-diag-node-licenses.mjs"
  printf '%s\n' "$TEST_GIT_HEAD" >"$SOURCE_FIXTURE/.git/HEAD"
  printf '%s\n' 'MIT License' >"$SOURCE_FIXTURE/LICENSE"
  printf '%s\n' 'export {};' >"$SOURCE_FIXTURE/languageserver/src/index.ts"
  printf '%s\n' 'module.exports = {};' >"$SOURCE_FIXTURE/node_modules/example/index.js"
  printf '%s\n' 'MIT License for example' >"$SOURCE_FIXTURE/node_modules/example/LICENSE"
  jq -n \
    --arg version "$TEST_VERSION" \
    '{name: "example", version: $version, license: "MIT"}' \
    >"$SOURCE_FIXTURE/node_modules/example/package.json"

  for unscoped in expressions languageserver languageservice workflow-parser; do
    jq -n \
      --arg name "@actions/$unscoped" \
      --arg version "$TEST_VERSION" \
      '{name: $name, version: $version, license: "MIT", engines: {node: ">= 20"}}' \
      >"$SOURCE_FIXTURE/$unscoped/package.json"
  done

  jq -n \
    --arg version "$TEST_VERSION" \
    --arg platform_path "node_modules/@esbuild/$platform" \
    --arg platform_os "$platform_os" \
    --arg platform_cpu "$platform_cpu" \
    '{
      packages: {
        expressions: {name: "@actions/expressions", version: $version, license: "MIT", engines: {node: ">= 20"}},
        languageserver: {name: "@actions/languageserver", version: $version, license: "MIT", engines: {node: ">= 20"}},
        languageservice: {name: "@actions/languageservice", version: $version, license: "MIT", engines: {node: ">= 20"}},
        "workflow-parser": {name: "@actions/workflow-parser", version: $version, license: "MIT", engines: {node: ">= 20"}},
        "node_modules/@actions/expressions": {resolved: "expressions", link: true},
        "node_modules/@actions/languageservice": {resolved: "languageservice", link: true},
        "node_modules/@actions/workflow-parser": {resolved: "workflow-parser", link: true},
        "node_modules/esbuild": {
          version: "0.27.1",
          resolved: "https://registry.npmjs.org/esbuild/-/esbuild-0.27.1.tgz",
          integrity: "sha512-esbuild"
        },
        ($platform_path): {
          version: "0.27.1",
          integrity: "sha512-platform",
          optional: true,
          os: [$platform_os],
          cpu: [$platform_cpu]
        },
        "node_modules/example": {
          version: $version,
          resolved: ("https://registry.npmjs.org/example/-/example-" + $version + ".tgz"),
          integrity: "sha512-example"
        }
      }
    }' >"$SOURCE_FIXTURE/package-lock.json"

  cat >"$FIXTURE_BUNDLE" <<'JS'
// ../node_modules/example/index.js
// actions/readFile
module.exports = {};
JS
  cp "$FIXTURE_BUNDLE" "$archive_root/package/dist/cli.bundle.cjs"
  printf '%s\n' 'MIT License for actions/languageservices' >"$archive_root/package/LICENSE"
  tar -czf "$ARCHIVE" -C "$archive_root" package
  write_bash_stub "$MOCK_BIN/openssl" <<'SH'
printf '%s' 'fixture-sha512-digest'
SH
  TEST_INTEGRITY="sha512-$("$MOCK_BIN/openssl" dgst -sha512 -binary "$ARCHIVE" | base64 --wrap=0)"

  cat >"$FIXTURE_METAFILE" <<'JSON'
{
  "outputs": {
    "dist/cli.bundle.cjs": {
      "imports": [],
      "entryPoint": "src/index.ts",
      "inputs": {
        "src/index.ts": { "bytesInOutput": 1 },
        "../node_modules/example/index.js": { "bytesInOutput": 10 }
      },
      "bytes": 100
    }
  }
}
JSON

  jq -n \
    --arg version "$TEST_VERSION" \
    --arg git_head "$TEST_GIT_HEAD" \
    --arg integrity "$TEST_INTEGRITY" \
    '{
      name: "@actions/languageserver",
      version: $version,
      license: "MIT",
      engines: {node: ">= 20"},
      repository: {url: "git+https://github.com/actions/languageservices.git"},
      gitHead: $git_head,
      time: {($version): "2026-08-04T19:25:30.652Z"},
      dist: {
        integrity: $integrity,
        tarball: ("https://registry.npmjs.org/@actions/languageserver/-/languageserver-" + $version + ".tgz"),
        attestations: {url: "https://registry.npmjs.org/attestation", provenance: {predicateType: "https://slsa.dev/provenance/v1"}},
        signatures: [{keyid: "SHA256:key"}]
      }
    }' >"$METADATA_FIXTURE/languageserver.json"

  for unscoped in expressions languageservice workflow-parser; do
    mkdir -p "$TOOL_FIXTURE/node_modules/@actions/$unscoped/dist"
    printf '%s\n' 'MIT License for actions/languageservices' \
      >"$TOOL_FIXTURE/node_modules/@actions/$unscoped/LICENSE"
    printf '%s\n' 'export {};' \
      >"$TOOL_FIXTURE/node_modules/@actions/$unscoped/dist/index.js"
    jq -n \
      --arg name "@actions/$unscoped" \
      --arg version "$TEST_VERSION" \
      '{
        name: $name,
        version: $version,
        license: "MIT",
        engines: {node: ">= 20"},
        repository: {url: "https://github.com/actions/languageservices"}
      }' >"$TOOL_FIXTURE/node_modules/@actions/$unscoped/package.json"
    jq -n \
      --arg name "@actions/$unscoped" \
      --arg version "$TEST_VERSION" \
      --arg git_head "$TEST_GIT_HEAD" \
      --arg integrity "sha512-$unscoped" \
      --arg tarball "https://registry.npmjs.org/@actions/$unscoped/-/$unscoped-$TEST_VERSION.tgz" \
      '{
        name: $name,
        version: $version,
        license: "MIT",
        engines: {node: ">= 20"},
        repository: {url: "git+https://github.com/actions/languageservices.git"},
        gitHead: $git_head,
        dist: {
          integrity: $integrity,
          tarball: $tarball,
          attestations: {provenance: {predicateType: "https://slsa.dev/provenance/v1"}},
          signatures: [{keyid: "SHA256:key"}]
        }
      }' >"$METADATA_FIXTURE/$unscoped.json"
  done
  cat >"$TOOL_FIXTURE/node_modules/@actions/expressions/dist/index.js" <<'JS'
export class FeatureFlags {
  constructor(features = {}) {
    this.features = features;
  }

  getEnabledFeatures() {
    if (!this.features.all) return [];
    return ["fixtureFeature", "otherFixtureFeature"].filter(
      (feature) => this.features[feature] !== false,
    );
  }
}
JS
  jq '.type = "module"' \
    "$TOOL_FIXTURE/node_modules/@actions/expressions/package.json" \
    >"$BATS_TEST_TMPDIR/expressions-package.json"
  mv "$BATS_TEST_TMPDIR/expressions-package.json" \
    "$TOOL_FIXTURE/node_modules/@actions/expressions/package.json"

  cp "$FIXTURE_BUNDLE" \
    "$TOOL_FIXTURE/node_modules/@actions/languageserver/dist/cli.bundle.cjs"
  cp "$archive_root/package/LICENSE" \
    "$TOOL_FIXTURE/node_modules/@actions/languageserver/LICENSE"
  jq -n \
    --arg version "$TEST_VERSION" \
    '{
      name: "@actions/languageserver",
      version: $version,
      license: "MIT",
      engines: {node: ">= 20"},
      repository: {url: "https://github.com/actions/languageservices"}
    }' >"$TOOL_FIXTURE/node_modules/@actions/languageserver/package.json"

  jq -n \
    --arg version "$TEST_VERSION" \
    --arg integrity "$TEST_INTEGRITY" \
    --arg platform_path "node_modules/@esbuild/$platform" \
    '{
      packages: {
        "node_modules/@actions/expressions": {
          version: $version,
          resolved: ("https://registry.npmjs.org/@actions/expressions/-/expressions-" + $version + ".tgz"),
          integrity: "sha512-expressions"
        },
        "node_modules/@actions/languageserver": {
          version: $version,
          resolved: ("https://registry.npmjs.org/@actions/languageserver/-/languageserver-" + $version + ".tgz"),
          integrity: $integrity
        },
        "node_modules/@actions/languageservice": {
          version: $version,
          resolved: ("https://registry.npmjs.org/@actions/languageservice/-/languageservice-" + $version + ".tgz"),
          integrity: "sha512-languageservice"
        },
        "node_modules/@actions/workflow-parser": {
          version: $version,
          resolved: ("https://registry.npmjs.org/@actions/workflow-parser/-/workflow-parser-" + $version + ".tgz"),
          integrity: "sha512-workflow-parser"
        },
        "node_modules/esbuild": {
          version: "0.27.1",
          resolved: "https://registry.npmjs.org/esbuild/-/esbuild-0.27.1.tgz",
          integrity: "sha512-esbuild"
        },
        ($platform_path): {
          version: "0.27.1",
          integrity: "sha512-platform",
          optional: true
        }
      }
    }' >"$TOOL_FIXTURE/package-lock.json"

  cat >"$TOOL_FIXTURE/node_modules/esbuild/bin/esbuild" <<'JS'
const { copyFileSync, mkdirSync } = require("node:fs");
const path = require("node:path");

if (process.argv.includes("--version")) {
  process.stdout.write("0.27.1\n");
  process.exit(0);
}
const output = process.argv.find((argument) => argument.startsWith("--outfile=")).slice(10);
const metafile = process.argv.find((argument) => argument.startsWith("--metafile=")).slice(11);
mkdirSync(path.dirname(output), { recursive: true });
copyFileSync(process.env.FIXTURE_BUNDLE, output);
copyFileSync(process.env.FIXTURE_METAFILE, metafile);
JS

  write_bash_stub "$MOCK_BIN/git" <<'SH'
set -euo pipefail
if [[ ${1-} == rev-parse && ${2-} == --show-toplevel ]]; then
  printf '%s\n' "$REPO_ROOT"
elif [[ " $* " == *" clone "* ]]; then
  destination=${!#}
  cp -R "$SOURCE_FIXTURE/." "$destination"
elif [[ " $* " == *" checkout "* ]]; then
  exit 0
elif [[ " $* " == *" rev-parse HEAD "* ]]; then
  printf '%s\n' "$TEST_GIT_HEAD"
else
  printf 'unexpected git invocation: %s\n' "$*" >&2
  exit 1
fi
SH
  write_bash_stub "$MOCK_BIN/pnpm" <<'SH'
set -euo pipefail
case ${2-} in
  '@actions/languageserver@latest') file=languageserver.json ;;
  '@actions/expressions@'*) file=expressions.json ;;
  '@actions/languageservice@'*) file=languageservice.json ;;
  '@actions/workflow-parser@'*) file=workflow-parser.json ;;
  *) printf 'unexpected pnpm invocation: %s\n' "$*" >&2; exit 1 ;;
esac
cat "$METADATA_FIXTURE/$file"
SH
  write_bash_stub "$MOCK_BIN/npm" <<'SH'
set -euo pipefail
[[ $HOME == */home && $npm_config_cache == "${HOME%/*}/npm-cache" ]]
[[ $npm_config_userconfig == /dev/null && ${!#} == --registry=https://registry.npmjs.org/ ]]
case ${1-} in
  ci) exit 0 ;;
  audit)
    [[ $2 == signatures && $3 == --prefix ]]
    printf '%s\n' "${4##*/}" >>"$TOOL_FIXTURE/audits"
    ;;
  install)
    prefix=
    while (($#)); do
      if [[ $1 == --prefix ]]; then
        prefix=$2
        break
      fi
      shift
    done
    test -n "$prefix"
    cp -R "$TOOL_FIXTURE/node_modules" "$prefix/node_modules"
    cp "$TOOL_FIXTURE/package-lock.json" "$prefix/package-lock.json"
    ;;
  *) printf 'unexpected npm invocation: %s\n' "$*" >&2; exit 1 ;;
esac
SH
  write_bash_stub "$MOCK_BIN/nix" <<'SH'
set -euo pipefail
jq -n --arg storePath "$ARCHIVE" '{storePath: $storePath}'
SH

  printf '%s\n' '{"version":"1.2.3"}' >"$SERVER_PIN"
}

run_updater() {
  run env -u GHA_DIAG_EXPERIMENTAL_FEATURE_EXTRACTOR \
    PATH="$MOCK_BIN:$PATH" \
    REPO_ROOT="$REPO_ROOT" \
    SOURCE_FIXTURE="$SOURCE_FIXTURE" \
    TOOL_FIXTURE="$TOOL_FIXTURE" \
    METADATA_FIXTURE="$METADATA_FIXTURE" \
    TEST_GIT_HEAD="$TEST_GIT_HEAD" \
    FIXTURE_BUNDLE="$FIXTURE_BUNDLE" \
    FIXTURE_METAFILE="$FIXTURE_METAFILE" \
    ARCHIVE="$ARCHIVE" \
    "$@" "$BASH_BIN" "$UPDATE_SCRIPT"
}

assert_no_update_files() {
  shopt -s nullglob
  local leftovers=("$PACKAGE_DIR"/.*.update.* "$VENDOR_DIR"/.*.update.*)
  [ "${#leftovers[@]}" -eq 0 ]
}

assert_verified_outputs() {
  cmp "$FIXTURE_BUNDLE" "$VENDOR_DIR/cli.bundle.cjs"
  jq -e --arg version "$TEST_VERSION" '
    .version == $version and
    .bundleReproduction.byteForByte == true and
    .registryVerification.sourceDependencies == true and
    .registryVerification.reproductionDependencies == true and
    .experimentalFeatures == ["fixtureFeature", "otherFixtureFeature"]
  ' "$SERVER_PIN"
  jq -e '.schemaVersion == "gha-diag-node-licenses-v2"' "$VENDOR_DIR/third-party-licenses.json"
  assert_no_update_files
}

assert_unpublished() {
  jq -e '. == {version: "1.2.3"}' "$SERVER_PIN"
  local file
  for file in "${VENDOR_FILES[@]}"; do
    [ ! -e "$file" ]
  done
  assert_no_update_files
}

@test "updater regenerates verified notices idempotently" {
  make_update_fixture

  run_updater

  [ "$status" -eq 0 ]
  [ "$(<"$TOOL_FIXTURE/audits")" = $'languageservices\nreproduction-tool' ]
  assert_verified_outputs
  sha256sum "${VENDOR_FILES[@]}" "$SERVER_PIN" >"$BATS_TEST_TMPDIR/first-hashes"

  run_updater

  [ "$status" -eq 0 ]
  sha256sum --check "$BATS_TEST_TMPDIR/first-hashes"
  assert_no_update_files
}

@test "updater rejects a modified package lock before publishing" {
  make_update_fixture
  local lock="$TOOL_FIXTURE/package-lock.json"
  jq '.packages["node_modules/@actions/expressions"].integrity = "modified"' "$lock" >"$lock.tmp"
  mv "$lock.tmp" "$lock"

  run_updater

  [ "$status" -eq 1 ]
  [[ "$output" == *"installed package does not match registry metadata: @actions/expressions"* ]]
  assert_unpublished
}

@test "updater rejects an installed package with a different identity" {
  make_update_fixture
  local manifest="$TOOL_FIXTURE/node_modules/@actions/languageserver/package.json"
  jq '.name = "@actions/other"' "$manifest" >"$manifest.tmp"
  mv "$manifest.tmp" "$manifest"

  run_updater

  [ "$status" -eq 1 ]
  [[ "$output" == *"installed language server manifest mismatch"* ]]
  assert_unpublished
}

@test "updater rejects a failed tar listing even after receiving both required paths" {
  make_update_fixture
  write_bash_stub "$MOCK_BIN/tar" <<'SH'
set -euo pipefail
"$REAL_TAR" "$@"
if [[ $1 == -tf ]]; then
  exit 9
fi
SH

  run_updater REAL_TAR="$(command -v tar)"

  [ "$status" -eq 9 ]
  [[ "$output" == *"gha-diag: cannot list the language server archive"* ]]
  assert_unpublished
}

@test "updater requires exactly one bundle and one license in the archive" {
  make_update_fixture
  tar -czf "$ARCHIVE" -C "$BATS_TEST_TMPDIR/archive" package package/LICENSE

  run_updater

  [ "$status" -eq 1 ]
  [[ "$output" == *"expected one language server bundle and one license"* ]]
  assert_unpublished
}

@test "updater rejects an oversized bundle before changing outputs" {
  make_update_fixture
  head -c 16777217 /dev/zero \
    >"$BATS_TEST_TMPDIR/archive/package/dist/cli.bundle.cjs"
  tar -czf "$ARCHIVE" -C "$BATS_TEST_TMPDIR/archive" package

  run_updater

  [ "$status" -ne 0 ]
  [[ "$output" == *"language server bundle exceeds the 16 MiB extraction limit"* ]]
  assert_unpublished
}

fail_publication_at() {
  write_bash_stub "$MOCK_BIN/mv" <<'SH'
set -euo pipefail
if [[ $1 == *.update.* && $1 != *.backup && $2 == */"$FAIL_AT" ]]; then
  printf '%s\n' "$VENDOR_DIR"/*
  exit 75
fi
exec "$REAL_MV" "$@"
SH

  run_updater FAIL_AT="$1" VENDOR_DIR="$VENDOR_DIR" REAL_MV="$(command -v mv)"
  [ "$status" -eq 75 ]
}

@test "updater restores existing outputs after a partial publication" {
  make_update_fixture
  local file
  for file in "${VENDOR_FILES[@]}"; do
    printf 'old-%s\n' "${file##*/}" >"$file"
  done
  sha256sum "${VENDOR_FILES[@]}" "$SERVER_PIN" >"$BATS_TEST_TMPDIR/before-failure"

  fail_publication_at vendor/LICENSE

  sha256sum --check "$BATS_TEST_TMPDIR/before-failure"
  assert_no_update_files
}

@test "updater removes newly published files if the final metadata rename fails" {
  make_update_fixture

  fail_publication_at language-server.json

  local file
  for file in "${VENDOR_FILES[@]}"; do
    grep -Fxq "$file" <<<"$output"
  done
  assert_unpublished
}

@test "updater defers TERM received between rename and state recording" {
  make_update_fixture
  local real_mv
  real_mv=$(command -v mv)

  write_bash_stub "$MOCK_BIN/mv" <<'SH'
set -euo pipefail
if [[ ${GHA_DIAG_SIGNAL_AFTER_RENAME-} == true && ${1-} == *.update.* && ${1-} != *.backup && ${2-} == */vendor/cli.bundle.cjs ]]; then
  "$REAL_MV" "$@"
  kill -TERM "$PPID"
  exit 0
fi
exec "$REAL_MV" "$@"
SH

  run_updater GHA_DIAG_SIGNAL_AFTER_RENAME=true REAL_MV="$real_mv"

  [ "$status" -eq 143 ]
  assert_verified_outputs
}

@test "updater rejects a non-semver language server release" {
  write_bash_stub "$MOCK_BIN/pnpm" <<'EOF'
cat <<'JSON'
{
  "name": "@actions/languageserver",
  "version": "latest",
  "engines": { "node": ">= 20" },
  "repository": { "url": "git+https://github.com/actions/languageservices.git" },
  "gitHead": "b71ac284fc6a7382c22ecbf3e0009a6ae216823b",
  "time": {
    "latest": "2026-08-04T19:25:30.652Z",
    "modified": "2026-08-04T19:25:31.004Z"
  },
  "dist": {
    "integrity": "sha512-placeholder",
    "tarball": "https://registry.npmjs.org/@actions/languageserver/-/languageserver-latest.tgz",
    "attestations": {
      "url": "https://registry.npmjs.org/attestation",
      "provenance": { "predicateType": "https://slsa.dev/provenance/v1" }
    },
    "signatures": [{ "keyid": "SHA256:key" }]
  }
}
JSON
EOF

  run env PATH="$MOCK_BIN:$PATH" bash "$UPDATE_SCRIPT"

  [ "$status" -ne 0 ]
  [[ "$output" == *"unsupported language server version"* ]]
}
