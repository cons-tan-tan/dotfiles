{
  bashInteractive,
  callPackage,
  ghApiGet,
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  openssl,
  pin ? builtins.fromJSON (builtins.readFile ./pin.json),
}:
let
  updater = callPackage ../../_scripts/update-shellfirm.nix { inherit ghApiGet; };
in
rustPlatform.buildRustPackage rec {
  pname = "shellfirm";
  inherit (pin) version;

  src = fetchFromGitHub {
    owner = "kaplanelad";
    repo = "shellfirm";
    rev = "v${version}";
    hash = pin.srcHash;
  };

  cargoLock.lockFile = ./Cargo.lock;

  patches = [
    # Ratatui 0.29 pins lru 0.12, which cannot receive the fixes for
    # RUSTSEC-2026-0002 and RUSTSEC-2026-0253. Update the TUI crates together.
    ./ratatui-0.30.patch
    # With regex-syntax 0.8.12, alternation branches can retain a shared prefix.
    # Minimize each inexact literal set before the combined set hits MAX_LITS.
    ./minimize-prefilter-literals.patch
    ./sigterm-timeout-test.patch
    # The Bash hook matches English parser diagnostics to detect incomplete input.
    ./bash-diagnostic-locale.patch
  ];

  # Keep the release source while advancing vulnerable transitive dependencies
  # in the repository-owned lockfile. cargoSetup validates this copy against
  # the vendored dependency set before building.
  postPatch = ''
    cp ${./Cargo.lock} Cargo.lock
  '';

  cargoBuildFlags = [
    "--package"
    pname
  ];
  cargoTestFlags = cargoBuildFlags;

  # Upstream banner tests compare plain text even when the builder supports ANSI colors.
  preCheck = ''
    export CLICOLOR=0
    export CLICOLOR_FORCE=0
  '';

  nativeBuildInputs = [ pkg-config ];
  # The Bash hook tests exercise readline, which stdenv's minimal Bash omits.
  nativeCheckInputs = [ bashInteractive ];
  buildInputs = [ openssl ];

  passthru = {
    updateScript = lib.getExe updater;
    updateScriptName = "shellfirm";
    updateScriptDescription = "Update shellfirm with nix-update and synchronize Cargo locks";
  };

  meta = with lib; {
    description = "Safety guardrails for AI coding agents and human terminal commands";
    homepage = "https://github.com/kaplanelad/shellfirm";
    license = with licenses; [
      asl20
      mit
    ];
    mainProgram = "shellfirm";
  };
}
