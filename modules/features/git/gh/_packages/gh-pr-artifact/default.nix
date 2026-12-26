{
  lib,
  stdenvNoCC,
  release,
}:
stdenvNoCC.mkDerivation {
  pname = "gh-pr-artifact";
  inherit (release) src version;

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/gh-pr-artifact"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/gh-pr-artifact" --help > /dev/null
    runHook postInstallCheck
  '';

  passthru = {
    inherit (release) updateScript;
    updateScriptName = "gh-pr-artifact";
    updateScriptDescription = "Update the gh-pr-artifact extension and skill together";
  };

  meta = {
    description = "GitHub CLI extension for managing pull request artifacts";
    homepage = "https://github.com/github/gh-pr-artifact";
    license = lib.licenses.mit;
    inherit (release) platforms;
    mainProgram = "gh-pr-artifact";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
