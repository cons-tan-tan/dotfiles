{
  aws-lc,
  herdr-core,
  lib,
  pkg-config,
  rustPlatform,
  src,
  wslPatch,
}:
herdr-core.overrideAttrs (prev: {
  inherit src;
  version = (lib.importTOML "${src}/crates/herdr-core/Cargo.toml").package.version;
  cargoDeps = rustPlatform.importCargoLock { lockFile = "${src}/Cargo.lock"; };
  nativeBuildInputs = prev.nativeBuildInputs ++ [ pkg-config ];
  buildInputs = (prev.buildInputs or [ ]) ++ [ aws-lc ];

  patches = (prev.patches or [ ]) ++ [ wslPatch ];

  # The nixpkgs 0.1.20 substitutions fail on tests that now use HC_TEST_TMPDIR.
  postPatch = builtins.head (lib.splitString "# The tests use /var/tmp" prev.postPatch) + ''
    substituteInPlace crates/herdr-core/src/platform/systemd.rs \
      --replace-fail /var/tmp "$TMPDIR" \
      --replace-fail /bin/sleep "$(command -v sleep)"
    substituteInPlace crates/herdr-core/src/remote/tests.rs \
      --replace-fail /var/tmp "$TMPDIR"
  '';
  doCheck = true;
  cargoTestFlags = [
    "--lib"
    "--test"
    "foreground"
  ];
  env = prev.env // {
    # CI's TMPDIR makes the fake holder's Unix socket path exceed SUN_LEN.
    HC_TEST_TMPDIR = "/tmp";
    CARGO_PROFILE_RELEASE_LTO = "thin";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
  };
})
