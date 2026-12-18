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
    description = "Decrypt and atomically install manifest-managed secrets";
    license = lib.licenses.cc0;
    mainProgram = "apply-secrets";
  };
}
