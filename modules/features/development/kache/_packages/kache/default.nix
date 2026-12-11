{
  fetchurl,
  lib,
  stdenvNoCC,
}:
let
  version = "2.5.1";
  hashes = {
    x86_64-linux = "sha256-r4xPIFveZs9lDv012dkS+dYx46GcvkEIUGABhsudAPE=";
    aarch64-linux = "sha256-GD9saQBv43dBvQwt61Z0eBU0n3dgaVJi28pxsbuD3pM=";
  };
  archive = "kache-${stdenvNoCC.hostPlatform.parsed.cpu.name}-unknown-linux-musl.tar.gz";
in
stdenvNoCC.mkDerivation {
  pname = "kache";
  inherit version;
  src = fetchurl {
    url = "https://github.com/kunobi-ninja/kache/releases/download/v${version}/${archive}";
    hash = hashes.${stdenvNoCC.hostPlatform.system};
  };
  sourceRoot = ".";
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    install -Dt "$out/bin" kache kache-engine kache-cl kache-clang-cl
    runHook postInstall
  '';
  meta = {
    mainProgram = "kache";
    platforms = builtins.attrNames hashes;
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
