{
  lib,
  stdenvNoCC,
  makeBinaryWrapper,
  chromium,
  agentBrowserSource,
  release,
}:
let
  inherit (release) version;
in
stdenvNoCC.mkDerivation {
  pname = "agent-browser";
  inherit version;

  inherit (release) src;

  dontUnpack = true;

  nativeBuildInputs = lib.optionals stdenvNoCC.hostPlatform.isLinux [
    makeBinaryWrapper
  ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/agent-browser"
    cp -r ${agentBrowserSource}/skills ${agentBrowserSource}/skill-data "$out/"
    runHook postInstall
  '';

  postFixup = lib.optionalString stdenvNoCC.hostPlatform.isLinux ''
    wrapProgram "$out/bin/agent-browser" \
      --set AGENT_BROWSER_EXECUTABLE_PATH "${chromium}/bin/chromium"
  '';

  passthru = {
    inherit (release) updateScript;
    updateScriptName = "agent-browser";
    updateScriptDescription = "Update agent-browser release input and native assets";
  };

  meta = {
    description = "Headless browser automation CLI for AI agents";
    homepage = "https://github.com/vercel-labs/agent-browser";
    changelog = "https://github.com/vercel-labs/agent-browser/releases/tag/v${version}";
    license = lib.licenses.asl20;
    inherit (release) platforms;
    mainProgram = "agent-browser";
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
  };
}
