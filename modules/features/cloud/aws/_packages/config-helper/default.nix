{
  lib,
  rustPlatform,
}:
let
  crate = import ../../../../../_lib/rust-crate.nix {
    inherit lib;
    root = ./.;
    extraFiles = [ ./tests ];
  };
in
rustPlatform.buildRustPackage {
  pname = crate.package.name;
  inherit (crate.package) version;
  inherit (crate) src cargoLock;
  cargoTestFlags = [
    "--all-targets"
    "--all-features"
  ];

  meta = {
    description = "Transactional AWS config mutation helper";
    license = lib.licenses.cc0;
    mainProgram = "aws-config-helper";
  };
}
