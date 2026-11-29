{ lib, llmAgents }:

# 生成された flake.nix の nixConfig が module authority と一致することを検証する。
let
  cache = import ../_data/cache.nix;
  flakeConfig = (import ../../../../../flake.nix).nixConfig;
  upstreamLock = lib.importJSON (llmAgents + "/flake.lock");
  identity = source: { inherit (source) rev narHash; };

in
{
  testFlakeNixConfigContainsSubstituters = {
    expr = flakeConfig.extra-substituters;
    expected = [
      "https://cache.nixos.org"
      cache.numtideSubstituter
      cache.nixCommunitySubstituter
      cache.tackSubstituter
    ];
  };

  testFlakeNixConfigContainsKeys = {
    expr = flakeConfig.extra-trusted-public-keys;
    expected = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      cache.numtideTrustedPublicKey
      cache.nixCommunityTrustedPublicKey
      cache.tackTrustedPublicKey
    ];
  };

  # Nix が新しく解決する推移的 input は上流 flake.lock より先へ進み得る。
  # 上流 CI と同じ store path を保ち、Numtide cache の miss を検知する。
  testLlmAgentsInputsMatchUpstreamLock = {
    expr = lib.mapAttrs (_: identity) llmAgents.inputs;
    expected = lib.mapAttrs (
      _: node: identity upstreamLock.nodes.${node}.locked
    ) upstreamLock.nodes.root.inputs;
  };
}
