{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  overlay = import (repoRoot + "/modules/features/development/watchexec/_overlays") {
    pin = {
      version = "1.2.3";
      assets = { };
    };
  };
  result = overlay { } {
    stdenv.hostPlatform = {
      system = "i686-darwin";
      isDarwin = true;
    };
    stdenvNoCC.mkDerivation = attrs: attrs;
    fetchurl = attrs: attrs;
  };
  cases.unsupportedSystem = {
    expression = builtins.seq nixpkgsPath result.watchexec.src.url;
    expectedFragment = "watchexec: unsupported system 'i686-darwin'";
  };
in
if caseName == null then cases else cases.${caseName}.expression
