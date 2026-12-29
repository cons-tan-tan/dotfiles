{ lib }:
let
  sourceForRoots =
    repoRoot: roots:
    lib.fileset.toSource {
      root = repoRoot;
      fileset = lib.fileset.unions (map (lib.fileset.fileFilter (file: file.hasExt "nix")) roots);
    };
  source = repoRoot: sourceForRoots repoRoot [ (repoRoot + "/modules") ];
in
{
  inherit source;

  # Ordinary suites get a partial repoRoot so unrelated features don't trigger rebuilds.
  # Cross-feature diagnostics belong in isolatedFailureCheck or a module suite.
  featureSource =
    repoRoot: suiteRelativePath:
    let
      owner = builtins.head (lib.splitString "/_tests/" suiteRelativePath);
    in
    if owner != suiteRelativePath && lib.hasPrefix "modules/features/" owner then
      sourceForRoots repoRoot [
        (repoRoot + "/${owner}")
        (repoRoot + "/modules/_lib")
      ]
    else
      source repoRoot;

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
