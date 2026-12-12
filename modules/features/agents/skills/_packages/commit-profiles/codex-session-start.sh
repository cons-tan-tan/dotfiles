cwd=$(jq -er 'select(.hook_event_name == "SessionStart") | .cwd | strings | select(startswith("/"))')
profile=$("$selector" --cwd "$cwd")
jq -ce --arg profile "$profile" '.[$profile] // error("Unknown commit profile")' "$contexts"
