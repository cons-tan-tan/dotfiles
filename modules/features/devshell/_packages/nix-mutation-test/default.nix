{
  bash,
  gitMinimal,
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
crate.build rustPlatform {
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
          gitMinimal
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
