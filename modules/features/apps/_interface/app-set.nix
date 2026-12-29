# Public apps and their validation strategies are derived from the same record.
# Shell apps use their production script as the validation. Custom apps must
# provide an independent validation derivation explicitly.
{ lib }:
let
  normalizeEntry =
    name: entry:
    let
      # mapAttrs' checks every shape while collecting names. Both projections
      # share the derivation check when the entry is selected.
      checked =
        valid: message: value:
        assert lib.assertMsg valid message;
        lib.nameValuePair name (
          assert lib.assertMsg (lib.isDerivation value.validation) message;
          value
        );
    in
    if !builtins.isAttrs entry then
      throw "app entry ${builtins.toJSON name} must be an attribute set"
    else if entry ? script then
      checked
        (
          builtins.attrNames entry == [
            "description"
            "script"
          ]
          && builtins.isString entry.description
          && entry.description != ""
        )
        "shell app entry ${builtins.toJSON name} must contain a non-empty description and script derivation only"
        {
          app = {
            type = "app";
            meta.description = entry.description;
            program = lib.getExe entry.script;
          };
          validation = entry.script;
        }
    else if entry ? app then
      checked
        (
          builtins.attrNames entry == [
            "app"
            "validation"
          ]
          && builtins.isAttrs entry.app
          && entry.app ? type
          && entry.app ? program
          && entry.app ? meta
        )
        "custom app entry ${builtins.toJSON name} must contain an app and exactly one validation derivation"
        entry
    else
      throw "app entry ${builtins.toJSON name} must be either a shell app or a custom app with validation";
in
{
  mkAppSet =
    args:
    if !builtins.isAttrs args || builtins.attrNames args != [ "entries" ] then
      throw "mkAppSet expects exactly an entries attribute"
    else if !builtins.isAttrs args.entries then
      throw "mkAppSet entries must be an attribute set"
    else
      let
        normalizedEntries = lib.mapAttrs' normalizeEntry args.entries;
      in
      builtins.seq normalizedEntries {
        apps = lib.mapAttrs (_: entry: entry.app) normalizedEntries;
        validationsByName = lib.mapAttrs (_: entry: entry.validation) normalizedEntries;
      };
}
