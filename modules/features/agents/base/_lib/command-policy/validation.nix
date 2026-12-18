{ lib }:
let
  matches = pattern: value: builtins.isString value && builtins.match pattern value != null;

  hasOnlyAttrs =
    allowed: value:
    builtins.isAttrs value && lib.all (name: lib.elem name allowed) (builtins.attrNames value);

  isNonBlankString = value: builtins.isString value && builtins.match "^[[:space:]]*$" value == null;
in
{
  inherit hasOnlyAttrs isNonBlankString;
  isExecutable = matches "^[a-zA-Z0-9_][a-zA-Z0-9_+@%.-]*$";
  isCommandToken = matches "^[a-zA-Z0-9_./:+@%=-]+$";
  isCommandOption = matches "^(--[a-zA-Z0-9][a-zA-Z0-9-]*|-[a-zA-Z0-9])$";
  isSelectorToken = value: value != "" && !lib.hasInfix ":" value;
  severities = [
    "Info"
    "Low"
    "Medium"
    "High"
    "Critical"
  ];
}
