{ lib }:
{
  # Keep the repository layout for imports without rebuilding on unrelated asset changes.
  source =
    repoRoot:
    lib.fileset.toSource {
      root = repoRoot;
      fileset = lib.fileset.fileFilter (file: file.hasExt "nix") (repoRoot + "/modules");
    };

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
