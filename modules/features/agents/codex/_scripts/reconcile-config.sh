if [[ $# != 3 || ($2 != --state-generator && $2 != --payload) ]]; then
  echo "usage: codex-config-reconcile <config.toml> (--state-generator <executable> | --payload <json>)" >&2
  exit 2
fi

config_path=$1
# Keep the candidate on the target filesystem so replacement remains atomic.
workspace=$(mktemp -d "${config_path}.hooks-XXXXXX")
trap 'rm -rf -- "$workspace"' EXIT
candidate="$workspace/config.toml"

case "$2" in
--state-generator)
  "$3" >"$workspace/hooks-state.json"
  "$config_helper" codex merge-payloads \
    "$base_payload" "$workspace/hooks-state.json" >"$workspace/merge-payload.json"
  merge_payload="$workspace/merge-payload.json"
  ;;
--payload)
  merge_payload=$3
  ;;
esac

codex_config_identity() {
  if [[ -e $config_path || -L $config_path ]]; then
    stat -Lc '%d:%i:%s:%y:%z' -- "$config_path"
  else
    printf '%s\n' absent
  fi
}

# Codex can save its own settings while the candidate is merged and validated.
before=$(codex_config_identity)
"$config_helper" merge "$config_path" "$merge_payload" "$candidate"
taplo check "$candidate"
taplo check --schema "file://$config_schema" "$candidate"

# New files and symlinks still need to be published as regular files.
cmp_status=1
if [[ ! -L $config_path && -f $config_path ]]; then
  cmp_status=0
  cmp -s -- "$config_path" "$candidate" || cmp_status=$?
  if ((cmp_status > 1)); then
    echo "codex-config-reconcile: cannot compare config with candidate" >&2
    exit "$cmp_status"
  fi
fi

after=$(codex_config_identity)
if [[ $before != "$after" ]]; then
  echo "codex-config-reconcile: config changed during reconciliation" >&2
  exit 1
fi
if ((cmp_status == 1)); then
  mv -fT -- "$candidate" "$config_path"
fi
