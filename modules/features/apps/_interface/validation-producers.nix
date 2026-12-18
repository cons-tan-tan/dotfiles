{ lib }:
sets:
let
  names = lib.concatMap builtins.attrNames sets;
  duplicateNames = import ../../../_lib/duplicate-names.nix { inherit lib; };
  duplicates = duplicateNames names;
in
assert lib.assertMsg (
  duplicates == [ ]
) "app-validation names must be unique across producers: ${builtins.toJSON duplicates}";
lib.mergeAttrsList sets
