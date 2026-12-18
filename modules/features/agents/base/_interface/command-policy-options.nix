# command policyの再帰treeとsemantic guard selectorのNix module schema。
{ lib, ... }:
let
  inherit (lib) mkOption types;

  schema = import ../_lib/command-policy/validation.nix { inherit lib; };

  validOptionSyntax =
    value:
    let
      valueTaking = value.valueTaking or [ ];
      optionalEquals = value.optionalEquals or [ ];
      aliases = valueTaking ++ optionalEquals;
    in
    schema.hasOptionSyntaxFields value
    && builtins.isList valueTaking
    && builtins.isList optionalEquals
    && lib.all schema.isCommandOption aliases
    && lib.lists.allUnique aliases;

  validDenyRule =
    rule:
    schema.hasDenyCondition rule
    && lib.all (
      group: builtins.isList group && group != [ ] && lib.all schema.isCommandOption group
    ) rule.when.options.all
    && lib.lists.allUnique (lib.concatLists rule.when.options.all)
    && schema.isNonBlankString (rule.reason or null)
    && schema.validAlternatives (rule.alternatives or null);

  validateCommandTree =
    tree:
    let
      validNode =
        isRoot: node:
        builtins.isAttrs node
        && (isRoot || builtins.attrNames node != [ ])
        && (
          if node ? decision then
            schema.hasTerminalShape node
            && validOptionSyntax node.optionSyntax
            && lib.all validDenyRule node.deny
            && (!(node ? guidance) || schema.isNonBlankString node.guidance)
          else
            lib.all (if isRoot then schema.isExecutable else schema.isCommandToken) (builtins.attrNames node)
            && lib.all (value: builtins.isBool value || validNode false value) (builtins.attrValues node)
        );
    in
    assert lib.assertMsg (validNode true tree)
      "agentCommandPolicy.commands must be a recursive command tree with boolean leaves or valid decision terminals";
    tree;

  validateSelectorMap =
    label: values:
    assert lib.assertMsg (lib.all schema.isSelectorToken (
      builtins.attrNames values
    )) "agentCommandPolicy.shellfirm.${label} has an invalid selector token";
    values;

  validateRuleTree =
    tree:
    let
      validNode =
        depth: node:
        builtins.isAttrs node
        && (depth == 0 || builtins.attrNames node != [ ])
        && lib.all schema.isSelectorToken (builtins.attrNames node)
        && lib.all (value: (builtins.isBool value && depth >= 1) || validNode (depth + 1) value) (
          builtins.attrValues node
        );
    in
    assert lib.assertMsg (validNode 0 tree)
      "agentCommandPolicy.shellfirm.rules must contain namespace and rule tokens before boolean leaves";
    tree;

  validateShellTree =
    tree: (import ../_lib/command-policy/shell-policy-schema.nix { inherit lib; }).validate tree;
  validateCommandGrammars =
    grammars: (import ../_lib/command-policy/grammar-schema.nix { inherit lib; }).validate grammars;
in
{
  options.agentCommandPolicy = {
    commandGrammars = mkOption {
      default = { };
      type = types.attrsOf types.anything;
      apply = validateCommandGrammars;
      description = "Executable-specific selector grammars used to canonicalize guarded command paths.";
    };

    commands = mkOption {
      default = { };
      type = types.attrsOf types.anything;
      apply = validateCommandTree;
      description = "Recursive command policy; boolean leaves are decisions and decision terminals add option-aware rules.";
    };

    shell = mkOption {
      default = { };
      type = types.attrsOf types.anything;
      apply = validateShellTree;
      description = "Implemented shell-syntax policy leaves; true allows, false denies, and absence leaves the agent default.";
    };

    shellfirm = mkOption {
      default = { };
      type = types.submodule {
        options = {
          enabled = mkOption {
            default = false;
            type = types.bool;
          };
          minimumSeverity = mkOption {
            default = "High";
            type = types.enum schema.severities;
          };
          categories = mkOption {
            default = { };
            type = types.attrsOf types.bool;
            apply = validateSelectorMap "categories";
          };
          ruleNamespaces = mkOption {
            default = { };
            type = types.attrsOf types.bool;
            apply = validateSelectorMap "ruleNamespaces";
          };
          rules = mkOption {
            default = { };
            type = types.attrsOf types.anything;
            apply = validateRuleTree;
          };
        };
      };
      description = "Shellfirm catalog selection policy.";
    };
  };
}
