: "${HERDR_BIN:?HERDR_BIN must be set}"
: "${HERDR_SLEEP_BIN:?HERDR_SLEEP_BIN must be set}"

needs_focus_workaround() {
  [[ -n ${WT_SESSION:-} && -n ${WSL_DISTRO_NAME:-} ]] || return 1
  [[ ${HERDR_WRAPPER_ASSUME_TTY:-} == 1 || -t 1 ]] || return 1
  case ${1-} in
  "" | --session | --no-session | --remote) return 0 ;;
  session) [[ ${2-} == attach ]] ;;
  *) return 1 ;;
  esac
}

# Windows Terminal 1.24 + WSL では focus reporting (?1004) が有効な
# herdr pane へ戻ると IME が日本語入力へ切り替わらなくなることがある。
# 他の terminal では herdr の focus tracking を維持したいので、
# Windows Terminal 上の WSL にだけ workaround を限定する。
if needs_focus_workaround "$@"; then
  if [ -n "${HERDR_WRAPPER_TRACE:-}" ]; then
    echo "workaround" >>"$HERDR_WRAPPER_TRACE"
  fi
  (
    "$HERDR_SLEEP_BIN" 1
    printf '\033[?1004l' >/dev/tty 2>/dev/null || true
  ) </dev/null >/dev/null 2>&1 &
fi

exec "$HERDR_BIN" "$@"
