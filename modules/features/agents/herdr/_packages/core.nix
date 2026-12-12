{
  aws-lc,
  herdr-core,
  lib,
  pkg-config,
  rustPlatform,
  src,
}:
herdr-core.overrideAttrs (prev: {
  inherit src;
  version = (lib.importTOML "${src}/crates/herdr-core/Cargo.toml").package.version;
  cargoDeps = rustPlatform.importCargoLock { lockFile = "${src}/Cargo.lock"; };
  nativeBuildInputs = prev.nativeBuildInputs ++ [ pkg-config ];
  buildInputs = (prev.buildInputs or [ ]) ++ [ aws-lc ];

  # Drop the test-only substitutions for nixpkgs' 0.1.20. Upstream uses HC_TEST_TMPDIR.
  postPatch = builtins.head (lib.splitString "# The tests use /var/tmp" prev.postPatch);
  doCheck = true;
  cargoTestFlags = [
    "--test"
    "foreground"
  ];
  preCheck = ''
    export HC_TEST_TMPDIR="$TMPDIR"
  '';
  env = prev.env // {
    CARGO_PROFILE_RELEASE_LTO = "thin";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
  };
})
