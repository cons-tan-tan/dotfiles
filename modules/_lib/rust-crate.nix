{
  lib,
  root,
  extraFiles ? [ ],
}:
let
  manifest = root + "/Cargo.toml";
  lockFile = root + "/Cargo.lock";
in
{
  inherit (lib.importTOML manifest) package;
  cargoLock = { inherit lockFile; };
  src = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions (
      [
        manifest
        lockFile
        (root + "/src")
      ]
      ++ extraFiles
    );
  };
}
