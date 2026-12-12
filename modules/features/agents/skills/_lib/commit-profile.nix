{
  arguments,
  lib,
  original,
  ...
}:
let
  introduction = "Create small, independently revertible Conventional Commits.";
  granularityStep = lib.concatStringsSep "\n" (
    lib.imap0 (
      index: line:
      if index == 0 then
        "2. ${line}"
      else if line == "" then
        ""
      else
        "   ${line}"
    ) (lib.splitString "\n" arguments.granularity)
  );
  replaceOnce =
    from: to: text:
    assert lib.assertMsg (
      builtins.length (lib.splitString from text) == 2
    ) "commit profile: expected exactly one granularity anchor; review the base skill change";
    builtins.replaceStrings [ from ] [ to ] text;
in
replaceOnce "2. ${arguments.originalStep}\n\n3. " "${granularityStep}\n\n3. " (
  replaceOnce introduction arguments.introduction original
)
