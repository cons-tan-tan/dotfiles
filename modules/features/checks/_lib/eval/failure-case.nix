{ lib }:
{
  # Both runners use the case name as a filename and match literal text
  # against the root diagnostic.
  invalidNames = builtins.filter (name: builtins.match "^[a-z][A-Za-z0-9]*$" name == null);
  validFragment =
    fragment:
    builtins.isString fragment
    && builtins.match "[[:space:]]*" fragment == null
    && !lib.hasInfix "\n" fragment
    && builtins.stringLength fragment <= 256;
}
