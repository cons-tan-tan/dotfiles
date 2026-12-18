{ lib }:
entries:
let
  inherit (import ./skill-policy.nix { inherit lib; }) isSkillName;
  allowedEntryAttrs = [
    "definition"
    "enable"
    "name"
    "provenance"
  ];
  validProvenance = [
    "external"
    "local"
  ];
  validateEntry =
    entry:
    assert lib.assertMsg (builtins.isAttrs entry) "agent skill contributions must be attribute sets";
    assert lib.assertMsg (lib.all (name: lib.elem name allowedEntryAttrs) (
      builtins.attrNames entry
    )) "agent skill contribution contains unknown attributes";
    assert lib.assertMsg (
      entry ? name && isSkillName entry.name
    ) "agent skill contribution has an invalid name";
    assert lib.assertMsg (
      entry ? definition && builtins.isAttrs entry.definition
    ) "agent skill contribution requires an attribute-set definition";
    assert lib.assertMsg (
      !entry ? enable || lib.isFunction entry.enable
    ) "agent skill contribution enable predicate must be a function";
    assert lib.assertMsg (
      entry ? provenance && lib.elem entry.provenance validProvenance
    ) "agent skill contribution has an invalid provenance";
    lib.nameValuePair entry.name {
      inherit (entry) definition provenance;
      enable =
        config:
        let
          enabled = (entry.enable or (_: true)) config;
        in
        assert lib.assertMsg (builtins.isBool enabled)
          "agent skill contribution enable predicate must return a boolean";
        enabled;
    };
  checked = map validateEntry entries;
  duplicates = import ../../../../_lib/duplicate-names.nix { inherit lib; };
  duplicateNames = duplicates (map (entry: entry.name) checked);
in
assert lib.assertMsg (
  duplicateNames == [ ]
) "agent skills contain duplicate names: ${lib.concatStringsSep ", " duplicateNames}";
builtins.listToAttrs checked
