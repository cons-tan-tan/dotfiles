jq -cn --args '$ARGS.positional' -- npm "$@" >>"$UPDATE_CALLS"
if [[ -n ${UPDATE_NPM_STATUS:-} ]]; then
  exit "$UPDATE_NPM_STATUS"
fi
node_dir=$3
mkdir -p "$node_dir"
jq '{dependencies: {"@nulab/bee": .version}}' "$UPDATE_METADATA" >"$node_dir/package.json"
jq '{lockfileVersion: 3, packages: {
  "": ., "node_modules/@nulab/bee": {version: .dependencies["@nulab/bee"]}
}}' "$node_dir/package.json" >"$node_dir/package-lock.json"
