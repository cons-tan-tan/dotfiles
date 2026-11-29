{
  lib,
  stdenv,
  stdenvNoCC,
  autoPatchelfHook,
  release,
}:
let
  inherit (release) version;
in

# Linux 版は glibc 動的リンク (interpreter /lib64/ld-linux-*.so.2) なので、
# autoPatchelfHook で Nix の glibc に向ける (Ubuntu-WSL では素でも動くが、
# NixOS では patch なしだと実行できない)。autoPatchelfHook は stdenv の
# dynamic linker 情報を使うため Linux では full stdenv にする。
(if stdenv.hostPlatform.isLinux then stdenv else stdenvNoCC).mkDerivation {
  pname = "agent-slack";
  inherit version;

  inherit (release) src;

  dontUnpack = true;

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  # libsecret-1.so.0 は dlopen 参照 (DT_NEEDED ではない) なので不要。
  # 必要になったら buildInputs に libsecret を追加する。

  # bun build --compile のバイナリは JS バンドルを .bun セクションに持つ。
  # strip で ELF が書き直されるとバンドルを見失い、素の bun として起動する。
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/agent-slack"
    runHook postInstall
  '';

  passthru = {
    inherit (release) updateScript;
    updateScriptName = "agent-slack";
    updateScriptDescription = "Update agent-slack release input and native assets";
  };

  meta = with lib; {
    description = "Slack automation CLI for AI agents";
    homepage = "https://github.com/stablyai/agent-slack";
    license = licenses.mit;
    inherit (release) platforms;
    mainProgram = "agent-slack";
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
  };
}
