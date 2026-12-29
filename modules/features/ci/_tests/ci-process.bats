#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  unset "${!MATRIX_OPTIMIZER_@}"
  export PYTHONDONTWRITEBYTECODE=1
  EMPTY_MATRIX='{"include":[]}'
  LINUX_MATRIX=$(optimizer_matrix linux-a)
  CI_SCRIPT_DIR="$DOTFILES_TEST_REPO_ROOT/modules/features/ci/_scripts"
  SUBSTITUTER_CHECK_SCRIPT="$CI_SCRIPT_DIR/verify_binary_substituters.sh"
}

optimizer_matrix() {
  jq -cn --args '
    {include: ($ARGS.positional | to_entries | map(
      ("/nix/store/" + ((.key | tostring) * 32) + "-" + .value + ".drv") as $drv |
      {drvPath: $drv, system: "x86_64-linux", name: .value, os: ["ubuntu-latest"], installables: ($drv + "^*")}
    ))}
  ' "$@"
}

run_hestia_matrix() {
  local matrix=$1 any_jobs
  shift
  any_jobs=$(jq -r '.include | length > 0' <<<"$matrix" 2>/dev/null) || any_jobs=invalid
  local stub_dir="$BATS_TEST_TMPDIR/matrix-optimizer-stubs"
  MATRIX_OUTPUT="$BATS_TEST_TMPDIR/matrix-output"
  MATRIX_SUMMARY="$BATS_TEST_TMPDIR/matrix-summary"
  : >"$MATRIX_OUTPUT"
  : >"$MATRIX_SUMMARY"
  mkdir -p "$stub_dir"

  write_bash_stub "$stub_dir/nix" <<'SH'
case "$OPTIMIZER_FAILURE" in
  dry-run-failed)
    printf 'dry-run failed\n' >&2
    exit 42
    ;;
  dry-run-bytes) printf '\xff' >&2 ;;
esac
index=0
for suffix in shared-1 shared-2 config-1 config-2 config-3 config-4 config-5 config-6 config-7 config-8 eval-1 quality-1; do
  index=$((index + 1))
  printf '  /nix/store/%032d-%s.drv\n' "$index" "$suffix" >&2
done
printf '[]\n'
SH
  write_bash_stub "$stub_dir/nix-store" <<'SH'
if [[ $OPTIMIZER_FAILURE == requisites-bytes ]]; then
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
    HESTIA_ANY_JOBS="$any_jobs" \
    HESTIA_MANIFEST_VERSION=12 \
    HESTIA_MATRIX="$matrix" \
    MATRIX_OUTPUT_MAX_CHARS=499000 \
    OPTIMIZER_FAILURE="" \
    PATH="$stub_dir:$PATH" \
    SYSTEM=x86_64-linux \
    "$@" python3 "$CI_SCRIPT_DIR/optimize_hestia_matrix.py"
}

assert_matrix_output() {
  printf 'matrix=%s\nany-jobs=%s\nmanifest-version=%s\n' "$@" | cmp - "$MATRIX_OUTPUT"
}

assert_matrix_rejected() {
  local reason=$1
  shift
  run_hestia_matrix "$@"
  [ "$status" -eq 1 ]
  [[ $output == *"error: $reason"* ]]
  [ ! -s "$MATRIX_OUTPUT" ]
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

@test "system matrix publishes empty and single groups without planning" {
  local linux_with_axis
  linux_with_axis=$(jq -c '.unexpected = ["axis"]' <<<"$LINUX_MATRIX")

  run_hestia_matrix "$linux_with_axis" OPTIMIZER_FAILURE=dry-run-failed
  [ "$status" -eq 0 ]
  [[ $output != *"optimization skipped"* ]]
  assert_matrix_output "$LINUX_MATRIX" true 12
  [[ $(<"$MATRIX_SUMMARY") == *"Status: not_needed"* ]]

  run_hestia_matrix "$EMPTY_MATRIX" HESTIA_MANIFEST_VERSION=0 OPTIMIZER_FAILURE=dry-run-failed
  [ "$status" -eq 0 ]
  [[ $output != *"optimization skipped"* ]]
  assert_matrix_output "$EMPTY_MATRIX" false 0
  [[ $(<"$MATRIX_SUMMARY") == *"Status: not_needed"* ]]
}

@test "system matrix optimization merges only beneficial static groups" {
  local matrix optimized
  matrix=$(optimizer_matrix configurations eval-tests quality | jq -c '.include[0].extra = "α"')
  optimized=$(jq -c '
    .include |= [
      (.[0] + {
        name: "configurations+eval-tests",
        installables: (.[0].installables + " " + .[1].installables)
      }),
      .[2]
    ]
  ' <<<"$matrix")

  run_hestia_matrix "$matrix"
  [ "$status" -eq 0 ]
  assert_matrix_output "$optimized" true 12
  [[ $(<"$MATRIX_SUMMARY") == *"Status: optimized; static groups: 3; build jobs: 2."* ]]
}

@test "system matrix optimization falls back after a dry-run failure or unreadable planning output" {
  local matrix failure reason
  matrix=$(optimizer_matrix configurations eval-tests)

  for failure in dry-run-failed dry-run-bytes requisites-bytes; do
    reason=0xff
    if [[ $failure == dry-run-failed ]]; then
      reason="Nix dry-run failed"
    fi
    run_hestia_matrix "$matrix" OPTIMIZER_FAILURE="$failure"
    [ "$status" -eq 0 ]
    [[ $output == "::warning::Hestia matrix optimization skipped: "*"$reason"* ]]
    assert_matrix_output "$matrix" true 12
    [[ $(<"$MATRIX_SUMMARY") == *"Status: fallback"* ]]
  done
}

@test "a single Hestia group cannot publish a malformed extra root" {
  local matrix
  matrix=$(optimizer_matrix only | jq -c '.include[0].installables += " /nix/store/extra.drv^*"')

  assert_matrix_rejected "invalid Hestia installables for only" "$matrix"
}

setup_hestia_build() {
  bats_require_minimum_version 1.5.0
  local stub_dir="$BATS_TEST_TMPDIR/build-stubs"
  mkdir -p "$stub_dir"
  first_drv=/nix/store/00000000000000000000000000000000-first.drv
  second_drv=/nix/store/11111111111111111111111111111111-second.drv
  export PATH="$stub_dir:$PATH"
  export BUILD_TRACE="$BATS_TEST_TMPDIR/build-trace"
  export HESTIA_BIN="$stub_dir/hestia"
  export INSTALLABLES="'$first_drv^*' $second_drv^*"
  export HESTIA_ATTR_PREFIX=lib.hestiaJobs.ci.x86_64-linux
  export PREFETCH_STATUS=0 CHECK_STATUS=0 MISSING_DRV="" GIT_STATUS=0 EVAL_STATUS=0 BUILD_STATUS=0

  local tool
  for tool in hestia nix-store git nix; do
    write_bash_stub "$stub_dir/$tool" <<'SH'
tool=${0##*/}
jq -cn --args '$ARGS.positional' -- "$tool" "$@" >>"$BUILD_TRACE"
case "$tool" in
  hestia) exit "$PREFETCH_STATUS" ;;
  nix-store)
    if [[ -n $MISSING_DRV ]]; then
      printf '%s\n' "$MISSING_DRV"
    fi
    exit "$CHECK_STATUS"
    ;;
  git) exit "$GIT_STATUS" ;;
  nix)
    if [[ $1 == eval ]]; then
      printf '{"different":"/nix/store/different.drv"}\n'
      exit "$EVAL_STATUS"
    fi
    exit "$BUILD_STATUS"
    ;;
esac
SH
  done
}

run_hestia_build() {
  : >"$BUILD_TRACE"
  run --separate-stderr env "$@" python3 "$CI_SCRIPT_DIR/run_hestia_build.py"
}

assert_build_trace() {
  jq -es --arg first "$first_drv" --arg second "$second_drv" \
    --arg prefix "$HESTIA_ATTR_PREFIX" --args '
    [$first + "^*", $second + "^*"] as $installables |
    {
      prefetch: (["hestia", "prefetch"] + $installables),
      check: ["nix-store", "--check-validity", "--print-invalid", $first, $second],
      checkout: ["git", "sparse-checkout", "disable"],
      eval: ["nix", "eval", "--json", (".#" + $prefix), "--apply",
             "jobs: builtins.mapAttrs (_: job: job.drvPath) jobs"],
      build: (["nix", "build", "--no-link"] + $installables)
    } as $calls |
    . == [$ARGS.positional[] | $calls[.]]
  ' -- "$@" <"$BUILD_TRACE"
}

@test "a single Hestia installable is prefetched and built unchanged" {
  setup_hestia_build
  local single='/nix/store/22222222222222222222222222222222-single.drv^*'
  run_hestia_build INSTALLABLES="$single"
  [ "$status" -eq 0 ]
  jq -es --arg single "$single" '
    . == [
      ["hestia", "prefetch", $single],
      ["nix", "build", "--no-link", $single]
    ]
  ' "$BUILD_TRACE"
}

@test "successful prefetch builds directly without checking or re-evaluating derivations" {
  setup_hestia_build
  local build_status
  for build_status in 0 27; do
    run_hestia_build BUILD_STATUS="$build_status"
    [ "$status" -eq "$build_status" ]
    assert_build_trace prefetch build
  done
}

@test "failed prefetch with all derivations present uses normal substitution" {
  setup_hestia_build
  local build_status
  for build_status in 0 27; do
    run_hestia_build PREFETCH_STATUS=42 BUILD_STATUS="$build_status"
    [ "$status" -eq "$build_status" ]
    [[ $stderr == *"falling back to normal Nix substitution"* ]]
    assert_build_trace prefetch check build
  done
}

@test "a missing non-first derivation restores the system once and builds the original row" {
  setup_hestia_build
  local system
  for system in x86_64-linux aarch64-darwin; do
    HESTIA_ATTR_PREFIX="lib.hestiaJobs.ci.$system"
    run_hestia_build PREFETCH_STATUS=42 MISSING_DRV="$second_drv" BUILD_STATUS=27
    [ "$status" -eq 27 ]
    [[ $stderr == *"re-evaluating $HESTIA_ATTR_PREFIX"* ]]
    assert_build_trace prefetch check checkout eval build
  done
}

@test "failed store query, checkout or evaluation stops recovery before the build" {
  setup_hestia_build
  local failure
  for failure in CHECK_STATUS=31 GIT_STATUS=32 EVAL_STATUS=33; do
    run_hestia_build PREFETCH_STATUS=42 MISSING_DRV="$second_drv" "$failure"
    [ "$status" -eq "${failure#*=}" ]
    case "$failure" in
    CHECK_STATUS=*) assert_build_trace prefetch check ;;
    GIT_STATUS=*) assert_build_trace prefetch check checkout ;;
    EVAL_STATUS=*) assert_build_trace prefetch check checkout eval ;;
    esac
  done
}

@test "missing Hestia build settings stop before prefetch" {
  setup_hestia_build
  local name
  for name in INSTALLABLES HESTIA_BIN HESTIA_ATTR_PREFIX; do
    run_hestia_build "$name="
    [ "$status" -eq 1 ]
    [ "$stderr" = "error: missing environment variable: $name" ]
    [ ! -s "$BUILD_TRACE" ]
  done
}

@test "missing Hestia executable stops before prefetch recovery or build" {
  setup_hestia_build
  local missing="$BATS_TEST_TMPDIR/missing-hestia"
  run_hestia_build HESTIA_BIN="$missing"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ $stderr == "error: "*"$missing"* ]]
  [ ! -s "$BUILD_TRACE" ]
}

@test "system matrix validation requires a matching manifest registration" {
  local invalid="Hestia manifest version is invalid for its matrix"
  assert_matrix_rejected "$invalid" "$(optimizer_matrix first second)" \
    HESTIA_MANIFEST_VERSION=0 OPTIMIZER_FAILURE=dry-run-failed
  [[ $(<"$MATRIX_SUMMARY") == *"Status: fallback"* ]]
  assert_matrix_rejected "$invalid" "$EMPTY_MATRIX" HESTIA_MANIFEST_VERSION=latest
  assert_matrix_rejected "$invalid" "$LINUX_MATRIX" HESTIA_MANIFEST_VERSION=18446744073709551616
  assert_matrix_rejected "Hestia any-jobs output does not match its matrix" "$LINUX_MATRIX" HESTIA_ANY_JOBS=false

  run_hestia_matrix "$LINUX_MATRIX" HESTIA_MANIFEST_VERSION=18446744073709551615
  [ "$status" -eq 0 ]
  assert_matrix_output "$LINUX_MATRIX" true 18446744073709551615
}

@test "system matrix validation rejects malformed, mixed, and oversized inputs" {
  assert_matrix_rejected "Hestia matrix is not valid JSON" '{'
  assert_matrix_rejected "Hestia matrix must contain an include array" '{}'
  assert_matrix_rejected "Hestia matrix row has invalid build fields" \
    "$(jq -c 'del(.include[0].name)' <<<"$LINUX_MATRIX")"
  assert_matrix_rejected "Hestia matrix row has invalid build fields" \
    "$(jq -c '.include[0].os = "ubuntu-latest"' <<<"$LINUX_MATRIX")"
  assert_matrix_rejected "Hestia matrix contains duplicate drvPaths" \
    "$(jq -c '.include += .include' <<<"$LINUX_MATRIX")"
  assert_matrix_rejected "Hestia matrix row belongs to another system" "$LINUX_MATRIX" SYSTEM=aarch64-darwin
  assert_matrix_rejected "Hestia matrix exceeds 256 rows" \
    "$(jq -c '.include = [range(257) as $i | .include[0]]' <<<"$LINUX_MATRIX")"
  assert_matrix_rejected "Hestia matrix exceeds the GitHub job output limit" \
    "$LINUX_MATRIX" MATRIX_OUTPUT_MAX_CHARS=20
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
