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
  cargoTestFlags = [ "--all-targets" ];

  meta = {
    description = "Shared semantic command guard for coding agent hooks";
    license = lib.licenses.cc0;
    mainProgram = "agent-command-guard";
  };
}
