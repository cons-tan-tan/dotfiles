# A source-only run may substitute a local script for a packaged tool.
check_nix_fixture() {
  local variable=$1
  if [[ ${DOTFILES_TEST_REQUIRE_FIXTURES:-} == 1 && -z ${!variable:-} ]]; then
    echo "Missing Nix test fixture: $variable" >&2
    return 1
  fi
}

require_nix_fixture() {
  local variable=$1
  local description=$2

  check_nix_fixture "$variable" || return 1
  if [[ -z ${!variable:-} ]]; then
    skip "$variable is only available in the Nix-backed Bats check: $description"
  fi
}

validate_nix_binary() {
  local variable=$1
  local path=${!variable:-}
  # Without a Nix fixture, setup skips each test individually.
  if [[ -z $path ]]; then
    return 0
  fi
  if [[ $path != /* ]]; then
    echo "$variable must be an absolute path" >&2
    return 1
  fi
  if [[ ! -x $path ]]; then
    echo "$variable is not executable: $path" >&2
    return 1
  fi
}

isolate_test_git() {
  # A hook or a linked worktree may have exported the caller's index and Git directory.
  unset "${!GIT_@}"
  export GIT_CONFIG_GLOBAL="$1" GIT_CONFIG_NOSYSTEM=1
}

init_test_repo() {
  isolate_test_git /dev/null
  git init --quiet "$1"
}

init_test_ghq() {
  isolate_test_git "$BATS_TEST_TMPDIR/gitconfig"
  unset GHQ_ROOT
  git config --global ghq.root "$1"
}

file_mode() {
  stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"
}

file_inode() {
  stat -c %i "$1" 2>/dev/null || stat -f %i "$1"
}

write_bash_stub() {
  local stub_path=$1
  local bash_path=$BASH

  # Nix build sandboxes have no /usr/bin/env, so stubs use Bash directly.
  if [[ $bash_path != /* ]]; then
    bash_path=$(type -P "$bash_path")
  fi

  printf '#!%s\n' "$bash_path" >"$stub_path"
  cat >>"$stub_path"
  chmod +x "$stub_path"
}
