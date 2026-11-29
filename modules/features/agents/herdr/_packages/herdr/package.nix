{
  lib,
  stdenvNoCC,
  release,
}:
stdenvNoCC.mkDerivation {
  pname = "herdr";
  inherit (release) src version;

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
    changelog = "https://github.com/herdrdev/herdr/releases/tag/v${release.version}";
    license = lib.licenses.agpl3Plus;
    inherit (release) platforms;
    mainProgram = "herdr";
  };
}
