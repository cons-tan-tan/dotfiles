{
  name,
  source,
  context,
  declaration ? import source,
}:
let
  descriptor = import ./call-descriptor.nix {
    inherit context source declaration;
    kind = "Home contract";
  };
in
if !builtins.isAttrs descriptor then
  throw "${toString source} must return a Home contract descriptor"
else if
  builtins.attrNames descriptor != [
    "describe"
    "expected"
  ]
then
  throw "${toString source} Home contract descriptor must contain exactly describe and expected"
else if !builtins.isFunction descriptor.describe || !builtins.isFunction descriptor.expected then
  throw "${toString source} Home contract descriptor fields must be functions"
else
  {
    inherit (descriptor) describe expected;
    name = "${name}-home-contract";
  }
