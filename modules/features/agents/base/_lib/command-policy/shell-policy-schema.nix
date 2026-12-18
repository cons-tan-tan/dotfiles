{ lib }:
let
  schema = import ./validation.nix { inherit lib; };
in
{
  validate =
    tree:
    if
      schema.hasOnlyAttrs [ "redirection" ] tree
      && (
        !(tree ? redirection)
        || (
          builtins.isAttrs tree.redirection
          && builtins.attrNames tree.redirection == [ "emptyFile" ]
          && builtins.isBool tree.redirection.emptyFile
        )
      )
    then
      tree
    else
      throw "agentCommandPolicy.shell supports only the boolean leaf redirection.emptyFile";
}
