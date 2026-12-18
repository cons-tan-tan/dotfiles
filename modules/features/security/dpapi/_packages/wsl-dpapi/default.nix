{
  lib,
  pkgsCross,
  rustPlatform,
}:
let
  crate = import ../../../../../_lib/rust-crate.nix {
    inherit lib;
    root = ./.;
  };
  nativeTests = crate.build rustPlatform {
    pname = "wsl-dpapi-native-tests";
    cargoTestFlags = [ "--all-targets" ];
    meta = {
      description = "Native unit tests for the WSL DPAPI envelope";
      license = lib.licenses.cc0;
      platforms = lib.platforms.linux;
    };
  };
in
# Windows 11 on Arm emulates x64 applications, so both WSL hosts use the same Windows target.
crate.build pkgsCross.mingw-ucrt-x86_64.rustPlatform {
  doCheck = false;
  passthru.tests = nativeTests;
  meta = {
    description = "Binary stdin/stdout bridge for Windows CurrentUser DPAPI from WSL";
    license = lib.licenses.cc0;
    mainProgram = "wsl-dpapi.exe";
    platforms = lib.platforms.windows;
  };
}
