# Public apps and their validation strategies are derived from the same record.
# Shell apps use their production script as the validation. Custom apps must
# provide an independent validation derivation explicitly.
{ lib }:
let
  normalizeEntry =
    name: entry:
    if !builtins.isAttrs entry then
      throw "app entry ${builtins.toJSON name} must be an attribute set"
    else if entry ? script then
      if
        builtins.attrNames entry != [
          "description"
          "script"
        ]
        || !builtins.isString entry.description
        || entry.description == ""
        || !lib.isDerivation entry.script
      then
        throw "shell app entry ${builtins.toJSON name} must contain a non-empty description and script derivation only"
      else
        {
          app = {
            type = "app";
            meta.description = entry.description;
            program = lib.getExe entry.script;
          };
          validation = entry.script;
        }
    else if entry ? app then
      if
        builtins.attrNames entry != [
          "app"
          "validation"
        ]
        || !builtins.isAttrs entry.app
        || !(entry.app ? type)
        || !(entry.app ? program)
        || !(entry.app ? meta)
        || !lib.isDerivation entry.validation
      then
        throw "custom app entry ${builtins.toJSON name} must contain an app and exactly one validation derivation"
      else
        entry
    else
      throw "app entry ${builtins.toJSON name} must be either a shell app or a custom app with validation";

  duplicateNames = import ../../../_lib/duplicate-names.nix { inherit lib; };
  validateNames = import ./validation-names.nix;
  result = apps: validationsByName: {
    inherit apps validationsByName;
    validations = builtins.attrValues validationsByName;
  };

  namesForMerge =
    appSet:
    if !builtins.isAttrs appSet || !(appSet ? apps) || !(appSet ? validationsByName) then
      throw "merged app sets must contain apps and validationsByName"
    else
      (validateNames {
        context = "merged input app set";
        inherit (appSet) apps;
        validations = appSet.validationsByName;
      }).appNames;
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
        normalizedEntries = lib.mapAttrs normalizeEntry args.entries;
        apps = lib.mapAttrs (_: entry: entry.app) normalizedEntries;
        validationsByName = lib.mapAttrs (_: entry: entry.validation) normalizedEntries;
      in
      # Validate every entry without forcing its derivation's contents.
      assert builtins.all builtins.isAttrs (builtins.attrValues normalizedEntries);
      result apps validationsByName;

  mergeAppSets =
    appSets:
    let
      # Each input has the same keys for both projections.
      duplicates = duplicateNames (lib.concatMap namesForMerge appSets);
    in
    if duplicates != [ ] then
      throw "app and validation names must be unique across app sets: apps=${builtins.toJSON duplicates}, validations=${builtins.toJSON duplicates}"
    else
      result (lib.mergeAttrsList (map (appSet: appSet.apps) appSets)) (
        lib.mergeAttrsList (map (appSet: appSet.validationsByName) appSets)
      );
}
