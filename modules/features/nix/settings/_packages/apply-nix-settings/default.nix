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
crate.build rustPlatform {
  cargoTestFlags = [
    "--all-targets"
    "--all-features"
  ];

  meta = {
    description = "Atomically apply repository-managed Nix daemon settings";
    license = lib.licenses.cc0;
    mainProgram = "apply-nix-settings";
  };
}
