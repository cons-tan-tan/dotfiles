#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  unset HESTIA_ORIGINAL_MATRIX "${!MATRIX_OPTIMIZER_@}"
  export PYTHONDONTWRITEBYTECODE=1
  EMPTY_MATRIX='{"include":[]}'
  LINUX_MATRIX=$(optimizer_matrix linux-a)
  CI_SCRIPT_DIR="$DOTFILES_TEST_REPO_ROOT/modules/features/ci/_scripts"
  HESTIA_MATRIX_OPTIMIZER="$CI_SCRIPT_DIR/optimize_hestia_matrix.py"
  HESTIA_MATRIX_VALIDATOR="$CI_SCRIPT_DIR/validate_hestia_matrix.py"
  SUBSTITUTER_CHECK_SCRIPT="$CI_SCRIPT_DIR/verify_binary_substituters.sh"
}

run_hestia_matrix_validation() {
  local matrix=$1
  local manifest_version=$2
  local system=${3:-x86_64-linux}
  local any_jobs=${4:-}
  local matrix_output_max_chars=${5:-499000}
  MATRIX_OUTPUT="$BATS_TEST_TMPDIR/matrix-output"
  : >"$MATRIX_OUTPUT"

  if [[ -z "$any_jobs" ]]; then
    any_jobs=$(jq -r '.include | length > 0' <<<"$matrix" 2>/dev/null) || any_jobs=invalid
  fi

  run env \
    GITHUB_OUTPUT="$MATRIX_OUTPUT" \
    HESTIA_ANY_JOBS="$any_jobs" \
    HESTIA_MANIFEST_VERSION="$manifest_version" \
    HESTIA_MATRIX="$matrix" \
    MATRIX_OUTPUT_MAX_CHARS="$matrix_output_max_chars" \
    SYSTEM="$system" \
    python3 "$HESTIA_MATRIX_VALIDATOR"
}

optimizer_matrix() {
  jq -cn --args '
    {include: ($ARGS.positional | to_entries | map(
      ("/nix/store/" + ((.key | tostring) * 32) + "-" + .value + ".drv") as $drv |
      {drvPath: $drv, system: "x86_64-linux", name: .value, os: ["ubuntu-latest"], installables: ($drv + "^*")}
    ))}
  ' "$@"
}

run_hestia_matrix_optimization() {
  local matrix=$1
  local nix_status=${2:-0}
  local stub_dir="$BATS_TEST_TMPDIR/matrix-optimizer-stubs"
  MATRIX_OUTPUT="$BATS_TEST_TMPDIR/optimized-matrix-output"
  MATRIX_SUMMARY="$BATS_TEST_TMPDIR/matrix-summary"
  : >"$MATRIX_OUTPUT"
  : >"$MATRIX_SUMMARY"
  mkdir -p "$stub_dir"

  write_bash_stub "$stub_dir/nix" <<'SH'
if [[ $OPTIMIZER_BAD_BYTES == dry-run ]]; then
  printf '\xff' >&2
fi
if [[ $OPTIMIZER_NIX_STATUS -ne 0 ]]; then
  printf 'dry-run failed\n' >&2
  exit "$OPTIMIZER_NIX_STATUS"
fi
index=0
for suffix in shared-1 shared-2 config-1 config-2 config-3 config-4 config-5 config-6 config-7 config-8 eval-1 quality-1; do
  index=$((index + 1))
  printf '  /nix/store/%032d-%s.drv\n' "$index" "$suffix" >&2
done
printf '[]\n'
SH
  write_bash_stub "$stub_dir/nix-store" <<'SH'
if [[ $OPTIMIZER_BAD_BYTES == requisites ]]; then
  printf '\xff'
fi
case "$3" in
  *-configurations.drv)
    index=0
    for suffix in shared-1 shared-2 config-1 config-2 config-3 config-4 config-5 config-6 config-7 config-8; do
      index=$((index + 1))
      printf '/nix/store/%032d-%s.drv\n' "$index" "$suffix"
    done
    ;;
  *-eval-tests.drv)
    printf '/nix/store/%032d-shared-1.drv\n' 1
    printf '/nix/store/%032d-shared-2.drv\n' 2
    printf '/nix/store/%032d-eval-1.drv\n' 11
    ;;
  *-quality.drv)
    printf '/nix/store/%032d-quality-1.drv\n' 12
    ;;
esac
SH

  run env \
    GITHUB_OUTPUT="$MATRIX_OUTPUT" \
    GITHUB_STEP_SUMMARY="$MATRIX_SUMMARY" \
    HESTIA_ANY_JOBS="$(jq -r '.include | length > 0' <<<"$matrix")" \
    HESTIA_MATRIX="$matrix" \
    OPTIMIZER_NIX_STATUS="$nix_status" \
    OPTIMIZER_BAD_BYTES="${3:-}" \
    PATH="$stub_dir:$PATH" \
    SYSTEM=x86_64-linux \
    python3 "$HESTIA_MATRIX_OPTIMIZER"
}

run_substituter_check() {
  local configured_substituters=$1
  local stub_dir="$BATS_TEST_TMPDIR/substituter-check-stubs"

  mkdir -p "$stub_dir"
  write_bash_stub "$stub_dir/nix" <<'SH'
if [[ "$*" != "config show substituters" ]]; then
  exit 2
fi
printf '%s\n' "$CONFIGURED_SUBSTITUTERS"
SH

  run env \
    PATH="$stub_dir:$PATH" \
    CONFIGURED_SUBSTITUTERS="$configured_substituters" \
    NIX_EXTRA_SUBSTITUTERS="https://cache.numtide.com?priority=50 https://nix-community.cachix.org" \
    bash "$SUBSTITUTER_CHECK_SCRIPT"
}

@test "system matrix validation preserves nonempty and empty matrices" {
  local linux_with_axis
  linux_with_axis=$(jq -c '.unexpected = ["axis"]' <<<"$LINUX_MATRIX")

  run_hestia_matrix_validation "$linux_with_axis" 12
  [ "$status" -eq 0 ]
  [ "$(sed -n 's/^any-jobs=//p' "$MATRIX_OUTPUT")" = true ]
  [ "$(sed -n 's/^manifest-version=//p' "$MATRIX_OUTPUT")" -eq 12 ]
  [ "$(sed -n 's/^matrix=//p' "$MATRIX_OUTPUT")" = "$LINUX_MATRIX" ]

  run_hestia_matrix_validation "$EMPTY_MATRIX" 0
  [ "$status" -eq 0 ]
  [ "$(sed -n 's/^any-jobs=//p' "$MATRIX_OUTPUT")" = false ]
  [ "$(sed -n 's/^matrix=//p' "$MATRIX_OUTPUT")" = "$EMPTY_MATRIX" ]
}

@test "system matrix optimization merges only beneficial static groups" {
  local matrix
  matrix=$(optimizer_matrix configurations eval-tests quality)

  run_hestia_matrix_optimization "$matrix"
  [ "$status" -eq 0 ]
  local optimized
  optimized=$(sed -n 's/^matrix=//p' "$MATRIX_OUTPUT")
  run jq -e '
    .include | length == 2
    and .[0].name == "configurations+eval-tests"
    and (.[0].installables | contains("configurations.drv^*"))
    and (.[0].installables | contains("eval-tests.drv^*"))
    and .[1].name == "quality"
  ' <<<"$optimized"
  [ "$status" -eq 0 ]
  [[ $(<"$MATRIX_SUMMARY") == *"Status: optimized; static groups: 3; build jobs: 2."* ]]

  HESTIA_ORIGINAL_MATRIX="$matrix" run_hestia_matrix_validation "$optimized" 12
  [ "$status" -eq 0 ]
  HESTIA_ORIGINAL_MATRIX="$matrix" run_hestia_matrix_validation "${optimized/ubuntu-latest/self-hosted}" 12
  [ "$status" -ne 0 ]
  [[ $output == *"does not conserve Hestia assignments"* ]]
  [ ! -s "$MATRIX_OUTPUT" ]
}

@test "system matrix optimization falls back after a dry-run failure or unreadable planning output" {
  local matrix bad_bytes nix_status
  matrix=$(optimizer_matrix configurations eval-tests)

  for bad_bytes in none dry-run requisites; do
    nix_status=0
    if [[ $bad_bytes == none ]]; then
      nix_status=1
    fi
    run_hestia_matrix_optimization "$matrix" "$nix_status" "$bad_bytes"
    [ "$status" -eq 0 ]
    [[ $output == *"::warning::Hestia matrix optimization skipped"* ]]
    [ "$(sed -n 's/^matrix=//p' "$MATRIX_OUTPUT")" = "$matrix" ]
    [[ $(<"$MATRIX_SUMMARY") == *"Status: fallback"* ]]
  done
}

@test "system matrix optimization skips Nix for empty and single groups" {
  local matrix single
  single=$(optimizer_matrix only)
  for matrix in "$EMPTY_MATRIX" "$single"; do
    run_hestia_matrix_optimization "$matrix" 42
    [ "$status" -eq 0 ]
    [[ $output != *"optimization skipped"* ]]
    [ "$(sed -n 's/^matrix=//p' "$MATRIX_OUTPUT")" = "$matrix" ]
    [[ $(<"$MATRIX_SUMMARY") == *"Status: not_needed"* ]]
  done
}

@test "a single Hestia group cannot publish a malformed extra root" {
  local matrix
  matrix=$(optimizer_matrix only | jq -c '.include[0].installables += " /nix/store/extra.drv^*"')

  run_hestia_matrix_optimization "$matrix"
  [ "$status" -ne 0 ]
  [[ $output == *"invalid Hestia installables for only"* ]]
  [ ! -s "$MATRIX_OUTPUT" ]

  run_hestia_matrix_validation "$matrix" 12
  [ "$status" -ne 0 ]
  [[ $output == *"invalid Hestia installables for only"* ]]
  [ ! -s "$MATRIX_OUTPUT" ]
}

setup_hestia_build() {
  local stub_dir="$BATS_TEST_TMPDIR/build-stubs"
  mkdir -p "$stub_dir"
  export PATH="$stub_dir:$PATH"
  export BUILD_TRACE="$BATS_TEST_TMPDIR/build-trace"
  export HESTIA_BIN="$stub_dir/hestia"
  export INSTALLABLES='/nix/store/first.drv^* /nix/store/second.drv^*'
  export HESTIA_ATTR_PREFIX=lib.hestiaJobs.ci.x86_64-linux
  export PREFETCH_STATUS=0 CHECK_STATUS=0 MISSING_DRV="" GIT_STATUS=0 EVAL_STATUS=0 BUILD_STATUS=0

  write_bash_stub "$stub_dir/hestia" <<'SH'
printf 'hestia %s\n' "$*" >>"$BUILD_TRACE"
exit "$PREFETCH_STATUS"
SH
  write_bash_stub "$stub_dir/nix-store" <<'SH'
printf 'nix-store %s\n' "$*" >>"$BUILD_TRACE"
if [[ -n $MISSING_DRV ]]; then
  printf '%s\n' "$MISSING_DRV"
fi
exit "$CHECK_STATUS"
SH
  write_bash_stub "$stub_dir/git" <<'SH'
printf 'git %s\n' "$*" >>"$BUILD_TRACE"
exit "$GIT_STATUS"
SH
  write_bash_stub "$stub_dir/nix" <<'SH'
printf 'nix %s\n' "$*" >>"$BUILD_TRACE"
if [[ $1 == eval ]]; then
  printf '{"different":"/nix/store/different.drv"}\n'
  exit "$EVAL_STATUS"
fi
exit "$BUILD_STATUS"
SH
}

@test "successful prefetch builds directly without checking or re-evaluating derivations" {
  setup_hestia_build
  run env BUILD_STATUS=27 python3 "$CI_SCRIPT_DIR/run_hestia_build.py"
  [ "$status" -eq 27 ]
  [ "$(<"$BUILD_TRACE")" = "hestia prefetch $INSTALLABLES
nix build --no-link $INSTALLABLES" ]
}

@test "failed prefetch with all derivations present uses normal substitution" {
  setup_hestia_build
  run env PREFETCH_STATUS=42 python3 "$CI_SCRIPT_DIR/run_hestia_build.py"
  [ "$status" -eq 0 ]
  [[ $output == *"falling back to normal Nix substitution"* ]]
  [ "$(<"$BUILD_TRACE")" = "hestia prefetch $INSTALLABLES
nix-store --check-validity --print-invalid /nix/store/first.drv /nix/store/second.drv
nix build --no-link $INSTALLABLES" ]
}

@test "a missing non-first derivation restores the system once and builds the original row" {
  setup_hestia_build
  local system
  for system in x86_64-linux aarch64-darwin; do
    : >"$BUILD_TRACE"
    run env PREFETCH_STATUS=42 MISSING_DRV=/nix/store/second.drv BUILD_STATUS=27 \
      HESTIA_ATTR_PREFIX="lib.hestiaJobs.ci.$system" python3 "$CI_SCRIPT_DIR/run_hestia_build.py"
    [ "$status" -eq 27 ]
    [[ $output == *"re-evaluating lib.hestiaJobs.ci.$system"* ]]
    [ "$(<"$BUILD_TRACE")" = "hestia prefetch $INSTALLABLES
nix-store --check-validity --print-invalid /nix/store/first.drv /nix/store/second.drv
git sparse-checkout disable
nix eval --json .#lib.hestiaJobs.ci.$system --apply jobs: builtins.mapAttrs (_: job: job.drvPath) jobs
nix build --no-link $INSTALLABLES" ]
  done
}

@test "failed store query, checkout or evaluation stops recovery before the build" {
  setup_hestia_build
  local failure
  for failure in CHECK_STATUS=31 GIT_STATUS=32 EVAL_STATUS=33; do
    : >"$BUILD_TRACE"
    run env PREFETCH_STATUS=42 MISSING_DRV=/nix/store/second.drv "$failure" \
      python3 "$CI_SCRIPT_DIR/run_hestia_build.py"
    [ "$status" -eq "${failure#*=}" ]
    [[ $(<"$BUILD_TRACE") != *"nix build"* ]]
  done
}

@test "system matrix validation requires a matching manifest registration" {

  run_hestia_matrix_validation "$LINUX_MATRIX" 0
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia manifest version is invalid for its matrix"* ]]

  run_hestia_matrix_validation "$LINUX_MATRIX" 12 x86_64-linux false
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia any-jobs output does not match its matrix"* ]]
}

@test "system matrix validation rejects malformed, mixed, and oversized inputs" {
  local incomplete='{"include":[{"drvPath":"/nix/store/linux-a.drv","system":"x86_64-linux"}]}'
  local invalid_os
  local mixed='{"include":[{"drvPath":"/nix/store/darwin-a.drv","system":"aarch64-darwin","name":"darwin-a","os":["macos-15"],"installables":"/nix/store/darwin-a.drv^*"}]}'
  local duplicate='{"include":[{"drvPath":"/nix/store/shared.drv","system":"x86_64-linux","name":"first","os":["ubuntu-latest"],"installables":"/nix/store/shared.drv^*"},{"drvPath":"/nix/store/shared.drv","system":"x86_64-linux","name":"second","os":["ubuntu-latest"],"installables":"/nix/store/shared.drv^*"}]}'
  local oversized

  run_hestia_matrix_validation '{' 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix is not valid JSON"* ]]

  run_hestia_matrix_validation '{}' 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix must contain an include array"* ]]

  run_hestia_matrix_validation "$incomplete" 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix row has invalid build fields"* ]]

  invalid_os=$(jq -c '.include[0].os = "ubuntu-latest"' <<<"$LINUX_MATRIX")
  run_hestia_matrix_validation "$invalid_os" 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix row has invalid build fields"* ]]

  run_hestia_matrix_validation "$duplicate" 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix contains duplicate drvPaths"* ]]

  run_hestia_matrix_validation "$mixed" 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix row belongs to another system"* ]]

  oversized=$(jq -cn '{include: [range(257) | {drvPath: ("/nix/store/" + tostring + ".drv"), system: "x86_64-linux", name: ("row-" + tostring), os: ["ubuntu-latest"], installables: ("/nix/store/" + tostring + ".drv^*")}]}')
  run_hestia_matrix_validation "$oversized" 1
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix exceeds 256 rows"* ]]

  run_hestia_matrix_validation "$EMPTY_MATRIX" latest
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia manifest version is invalid for its matrix"* ]]

  run_hestia_matrix_validation "$LINUX_MATRIX" 18446744073709551615
  [ "$status" -eq 0 ]
  [ "$(sed -n 's/^manifest-version=//p' "$MATRIX_OUTPUT")" = 18446744073709551615 ]

  run_hestia_matrix_validation "$LINUX_MATRIX" 18446744073709551616
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia manifest version is invalid for its matrix"* ]]

  run_hestia_matrix_validation "$LINUX_MATRIX" 1 x86_64-linux true 20
  [ "$status" -ne 0 ]
  [[ "$output" == *"Hestia matrix exceeds the GitHub job output limit"* ]]
}

@test "system lane accepts binary substituters with optional root slashes" {
  run_substituter_check \
    "https://cache.nixos.org https://cache.numtide.com?priority=50 https://nix-community.cachix.org http://127.0.0.1:37515"
  [ "$status" -eq 0 ]

  run_substituter_check \
    "http://127.0.0.1:1234/?priority=1 https://cache.nixos.org/ https://cache.numtide.com/?priority=50 https://nix-community.cachix.org/"
  [ "$status" -eq 0 ]
}

@test "system lane requires complete public substituter hostnames and priorities" {
  run_substituter_check \
    "https://cache.nixos.org.invalid https://cache.numtide.com?priority=50 https://nix-community.cachix.org http://127.0.0.1:37515"
  [ "$status" -eq 1 ]
  [ "$output" = "missing substituter: https://cache.nixos.org" ]

  run_substituter_check \
    "https://cache.nixos.org https://cache.numtide.com?priority=500 https://nix-community.cachix.org http://127.0.0.1:37515"
  [ "$status" -eq 1 ]
  [ "$output" = "missing substituter: https://cache.numtide.com?priority=50" ]
}

@test "system lane requires a loopback substituter with a decimal port and reports only the missing endpoint" {
  local public="https://cache.nixos.org https://cache.numtide.com?priority=50 https://nix-community.cachix.org"
  local endpoint
  for endpoint in \
    "" \
    "https://other.invalid/?next=http://127.0.0.1:37515" \
    "http://127.0.0.1:invalid" \
    "http://127.0.0.1:37515suffix"; do
    run_substituter_check "$public $endpoint"
    [ "$status" -eq 1 ]
    [ "$output" = "missing substituter: http://127.0.0.1:" ]
  done
}
