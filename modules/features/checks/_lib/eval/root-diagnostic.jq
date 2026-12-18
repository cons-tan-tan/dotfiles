split("\n")
| map(select(length > 0)) as $lines
| if ($lines | length) == 0 then
    error("Nix did not emit a structured diagnostic")
  elif all($lines[]; startswith("@nix ")) then
    $lines
  else
    error("Nix emitted a non-structured diagnostic line")
  end
| map(ltrimstr("@nix ") | fromjson)
| map(select(
    .action == "msg"
    and .level == 0
    and (.raw_msg | type) == "string"
  ))
| if length == 1 then
    .[0].raw_msg
  else
    error("expected exactly one root Nix diagnostic")
  end
| gsub("\u001b\\[[0-9;]*m"; "")
