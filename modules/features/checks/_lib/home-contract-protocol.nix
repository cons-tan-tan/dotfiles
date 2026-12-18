{ lib }:
let
  duplicateNames = import ../../../_lib/duplicate-names.nix { inherit lib; };
in
{
  validateDiscovery =
    { contractNames }:
    let
      duplicates = duplicateNames contractNames;
    in
    if contractNames == [ ] then
      throw "No Feature-owned Home contracts were discovered"
    else if duplicates != [ ] then
      throw "Duplicate Feature-owned Home contract names: ${builtins.toJSON duplicates}"
    else
      null;

  loadContract =
    {
      context,
      contractName,
      declaration,
      mkContract,
      source,
    }:
    let
      descriptor = import ./call-descriptor.nix {
        inherit context source declaration;
        kind = "Home contract";
      };
      descriptorNames = if builtins.isAttrs descriptor then builtins.attrNames descriptor else [ ];
    in
    if !builtins.isAttrs descriptor then
      throw "${source} must return a Home contract descriptor"
    else if
      descriptorNames != [
        "describe"
        "expected"
      ]
    then
      throw "${source} Home contract descriptor must contain exactly describe and expected"
    else if !builtins.isFunction descriptor.describe || !builtins.isFunction descriptor.expected then
      throw "${source} Home contract descriptor fields must be functions"
    else
      mkContract {
        inherit (descriptor) describe expected;
        name = "${contractName}-home-contract";
      };
}
