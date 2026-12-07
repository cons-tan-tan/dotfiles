{
  stdenvNoCC,
  src,
  jq,
  coreutils,
  procps,
  lib,
}:
stdenvNoCC.mkDerivation {
  pname = "herdr-agent-resume";
  version = src.shortRev or "unstable";
  inherit src;
  dontBuild = true;
  installPhase = ''
    mkdir -p "$out"
    cp -r agents bin lib LICENSE "$out/"
    # Keep the Home Manager link in saved resume commands across updates and GC.
    substituteInPlace "$out/bin/herdr-agent-hook" "$out/bin/herdr-agent-run" \
      --replace-fail 'cd -P' 'cd -L'
    substituteInPlace "$out/bin/herdr-agent-hook" \
      --replace-fail 'set -uo pipefail' 'set -uo pipefail
    export PATH="${
      lib.makeBinPath [
        coreutils
        jq
        procps
      ]
    }:$PATH"'
  '';
}
