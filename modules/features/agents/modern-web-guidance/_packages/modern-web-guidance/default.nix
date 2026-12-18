{
  lib,
  stdenvNoCC,
  fetchurl,
  makeWrapper,
  nodejs,
  nix-update-script,
}:
let
  skillDirectory = "skills/modern-web-guidance";
  installDirectory = "libexec/modern-web-guidance";
  installedSkill = "${installDirectory}/${skillDirectory}";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "modern-web-guidance";
  version = "1.0.3";

  # The npm archive bundles the CLI, search data, guides, and matching skill.
  # Keeping one source avoids independently updated skill-version identifiers.
  src = fetchurl {
    url = "https://registry.npmjs.org/modern-web-guidance/-/modern-web-guidance-${finalAttrs.version}.tgz";
    hash = "sha256-7dAu5G27zE41fFr1pWIm9Ak6Fw3Zt0/1vCUiYCSpubU=";
  };

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;

  postPatch = ''
    ${lib.getExe nodejs} ${./rewrite-references.mjs} ${skillDirectory}
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/${installDirectory}" "$out/bin"
    cp -R . "$out/${installDirectory}/"
    makeWrapper ${lib.getExe nodejs} "$out/bin/modern-web-guidance" \
      --add-flags "$out/${installedSkill}/modern-web.mjs"
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    ${lib.getExe nodejs} ${../../_tests/check-package.mjs} \
      "$out/bin/modern-web-guidance" \
      "$out/${installedSkill}" \
      ${lib.escapeShellArg finalAttrs.version}
    runHook postInstallCheck
  '';

  passthru = {
    skillRoot = "${finalAttrs.finalPackage}/${installedSkill}";
    updateScript = nix-update-script {
      attrPath = "modern-web-guidance";
      extraArgs = [
        "--file"
        "modules/features/nixpkgs/_interface/nix-update-package-set.nix"
      ];
    };
    updateScriptName = "modern-web-guidance";
    updateScriptDescription = "Update Modern Web Guidance CLI, guides, and skill together";
  };

  meta = {
    description = "Modern web platform guidance for coding agents";
    homepage = "https://github.com/GoogleChrome/modern-web-guidance";
    license = with lib.licenses; [
      asl20
      cc-by-40
    ];
    platforms = lib.platforms.unix;
    mainProgram = "modern-web-guidance";
  };
})
