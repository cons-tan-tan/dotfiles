{
  bash,
  lib,
  makeWrapper,
  nix,
  rsync,
  rustPlatform,
}:
let
  crate = import ../../../../_lib/rust-crate.nix {
    inherit lib;
    root = ./.;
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

  nativeBuildInputs = [ makeWrapper ];

  postInstall = ''
    wrapProgram "$out/bin/nix-mutation-test" \
      --prefix PATH : ${
        lib.makeBinPath [
          bash
          nix
          rsync
        ]
      }
  '';

  meta = {
    description = "Lossless AST-based mutation test runner for Nix expressions";
    license = lib.licenses.cc0;
    mainProgram = "nix-mutation-test";
  };
}
