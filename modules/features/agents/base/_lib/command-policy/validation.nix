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

  hasTerminalShape =
    node:
    hasOnlyAttrs [
      "decision"
      "deny"
      "guidance"
      "optionSyntax"
    ] node
    && builtins.isBool (node.decision or null)
    && builtins.isList (node.deny or null)
    && node.deny != [ ]
    && builtins.isAttrs (node.optionSyntax or null);

  hasOptionSyntaxFields = hasOnlyAttrs [
    "optionalEquals"
    "valueTaking"
  ];

  hasDenyCondition =
    rule:
    hasOnlyAttrs [
      "alternatives"
      "reason"
      "when"
    ] rule
    && hasOnlyAttrs [ "options" ] (rule.when or null)
    && hasOnlyAttrs [ "all" ] (rule.when.options or null)
    && builtins.isList (rule.when.options.all or null)
    && rule.when.options.all != [ ];

  validAlternatives =
    values:
    builtins.isList values
    && values != [ ]
    && lib.all isNonBlankString values
    && lib.lists.allUnique values;
}
