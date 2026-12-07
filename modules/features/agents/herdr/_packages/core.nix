{
  fetchurl,
  herdr-core,
  lib,
  stdenvNoCC,
}:
let
  version = "0.1.23";
  arch = stdenvNoCC.hostPlatform.parsed.cpu.name;
  hashes = {
    x86_64 = "c2779a183d8dae5183e08a3492b7fcb24e95d5da26386428365a884a9c02066d";
    aarch64 = "7ea2d4a3ed1d5b8b93331f72666aabf6e219dc73c1791a84ab4ff4a6ef93483d";
  };
in
# Use the release with OSC 7577 until the nixpkgs pin catches up.
if lib.versionAtLeast herdr-core.version version then
  herdr-core
else
  stdenvNoCC.mkDerivation {
    pname = "herdr-core";
    inherit version;
    src = fetchurl {
      url = "https://releases.herdr.dev/core/${version}/herdr-core-linux-${arch}.tar.gz";
      sha256 = hashes.${arch};
    };
    sourceRoot = ".";
    dontStrip = true;
    installPhase = ''
      install -Dm755 herdr-core "$out/bin/herdr-core"
      ln -s herdr-core "$out/bin/hc"
      install -Dm644 -t "$out/share/licenses/herdr-core" LICENSE THIRD-PARTY-NOTICES
      cp -rL ${herdr-core}/share/skills "$out/share/skills"
    '';
    inherit (herdr-core) meta;
  }
