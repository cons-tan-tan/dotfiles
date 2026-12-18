{
  lib,
  rustPlatform,
}:
let
  crate = import ../../../../../../_lib/rust-crate.nix {
    inherit lib;
    root = ./.;
    extraFiles = [ ./tests ];
  };
in
rustPlatform.buildRustPackage {
  pname = crate.package.name;
  inherit (crate.package) version;
  inherit (crate) src cargoLock;

  cargoBuildFlags = [
    "--bin"
    "sleepctl"
    "--bin"
    "sleepctld"
  ];

  cargoTestFlags = [ "--all-targets" ];

  meta = {
    description = "Run deadline-bound macOS sleep leases with thermal safeguards";
    license = lib.licenses.cc0;
    mainProgram = "sleepctl";
    platforms = lib.platforms.darwin;
  };
}
