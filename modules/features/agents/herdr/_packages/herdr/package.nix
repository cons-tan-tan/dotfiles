{
  lib,
  stdenvNoCC,
  source,
  release,
}:
let
  inherit (release) version;
in
{
  inherit (release) platforms version;
  src = source;

  # Use upstream release binaries on every supported platform so evaluation does
  # not need to import generated files from a fetched source derivation.
  package = stdenvNoCC.mkDerivation {
    pname = "herdr";
    inherit version;

    inherit (release) src;

    dontUnpack = true;

    installPhase = ''
      runHook preInstall
      install -Dm755 "$src" "$out/bin/herdr"
      runHook postInstall
    '';

    passthru = {
      inherit (release) updateScript;
      updateScriptName = "herdr";
      updateScriptDescription = "Update Herdr source and native release assets";
    };

    meta = {
      description = "Terminal workspace manager for AI coding agents";
      homepage = "https://herdr.dev";
      changelog = "https://github.com/herdrdev/herdr/releases/tag/v${version}";
      license = lib.licenses.agpl3Plus;
      inherit (release) platforms;
      mainProgram = "herdr";
    };
  };
}
