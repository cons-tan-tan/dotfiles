{ lib }:
entries:
let
  schema = import ./validation.nix { inherit lib; };

  allowedEntryAttrs = [
    "owner"
    "policy"
  ];
  allowedPolicyAttrs = [
    "commandGrammars"
    "commands"
    "shell"
    "shellfirm"
  ];
  duplicates = import ../../../../../_lib/duplicate-names.nix { inherit lib; };
  validateEntry =
    entry:
    assert lib.assertMsg (builtins.isAttrs entry) "agent-command-policy entries must be attribute sets";
    assert lib.assertMsg (schema.hasOnlyAttrs allowedEntryAttrs entry)
      "agent-command-policy entries support only owner and policy";
    assert lib.assertMsg (
      entry ? owner && schema.isNonBlankString entry.owner
    ) "agent-command-policy entries require a non-blank owner";
    assert lib.assertMsg (
      entry ? policy && builtins.isAttrs entry.policy && entry.policy != { }
    ) "agent-command-policy.${entry.owner}.policy must be a non-empty attribute set";
    assert lib.assertMsg (schema.hasOnlyAttrs allowedPolicyAttrs entry.policy)
      "agent-command-policy.${entry.owner}.policy contains an unknown top-level field";
    entry;
  # The same policy may be contributed through multiple feature imports.
  # Identical contributions are one owner; differing policies under one owner
  # remain an ownership error.
  checked = lib.unique (map validateEntry entries);
  owners = map (entry: entry.owner) checked;
  isSemanticCommand =
    path: value: path != [ ] && builtins.head path == "commands" && value ? decision;
  isExecutableGrammar = path: builtins.length path == 2 && builtins.head path == "commandGrammars";
  ownedLeaves =
    owner: path: value:
    if builtins.isAttrs value && !isSemanticCommand path value && !isExecutableGrammar path then
      lib.concatMap (name: ownedLeaves owner (path ++ [ name ]) value.${name}) (builtins.attrNames value)
    else
      [
        {
          inherit owner path;
        }
      ];
  leavesByEntry = map (entry: ownedLeaves entry.owner [ ] entry.policy) checked;
  ownership = builtins.concatLists leavesByEntry;
  duplicateOwners = duplicates owners;
  # A prefix and its descendants agree at any index present in every path.
  # Single-component leaves can reach aggregation before schema validation.
  keyIndex = if builtins.all (leaf: builtins.length leaf.path >= 2) ownership then 1 else 0;
  key = leaf: builtins.elemAt leaf.path keyIndex;
  candidates = builtins.groupBy key ownership;
  inherit (lib.lists) hasPrefix;
  conflicts = lib.concatMap (
    left:
    map
      (right: {
        path = if builtins.length left.path <= builtins.length right.path then left.path else right.path;
        owners = [
          left.owner
          right.owner
        ];
      })
      (
        builtins.filter (
          right:
          left.owner < right.owner && (hasPrefix left.path right.path || hasPrefix right.path left.path)
        ) candidates.${key left}
      )
  ) ownership;
  formatConflict =
    conflict:
    "${lib.concatStringsSep "." conflict.path} (${lib.concatStringsSep " and " conflict.owners})";
in
assert lib.assertMsg (
  duplicateOwners == [ ]
) "agent-command-policy contains duplicate owners: ${lib.concatStringsSep ", " duplicateOwners}";
assert lib.assertMsg (lib.all (
  leaves: leaves != [ ]
) leavesByEntry) "agent-command-policy fragments must own at least one policy leaf";
assert lib.assertMsg (conflicts == [ ])
  "agent-command-policy ownership conflicts: ${lib.concatStringsSep ", " (map formatConflict conflicts)}";
{
  inherit owners;
  modules = map (entry: {
    _file = "agent command policy contribution from ${entry.owner}";
    config.agentCommandPolicy = entry.policy;
  }) checked;
}
