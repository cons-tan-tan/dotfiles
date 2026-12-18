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
  cargoTestFlags = [ "--all-features" ];

  meta = {
    description = "Internal helper for transforming agent configuration and hook trust state";
    license = lib.licenses.cc0;
    mainProgram = "agent-config-helper";
  };
}
