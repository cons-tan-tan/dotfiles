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
    description = "Safe bootstrap and unlock verification for oo7 with WSL DPAPI";
    license = lib.licenses.cc0;
    mainProgram = "oo7-dpapi-bridge";
    platforms = lib.platforms.linux;
  };
}
