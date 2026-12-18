{
  lib,
  root,
  extraFiles ? [ ],
}:
let
  manifest = root + "/Cargo.toml";
  lockFile = root + "/Cargo.lock";
  inherit (lib.importTOML manifest) package;
  defaults = {
    pname = package.name;
    inherit (package) version;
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
  };
in
{
  inherit package;
  build = rustPlatform: args: rustPlatform.buildRustPackage (defaults // args);
}
