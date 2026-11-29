{ pkgs, lib }:
let
  consumer = (import ../../../../.tack) { resolverDir = ./tack-consumer; };
  registry = import ../_registry.nix {
    inherit pkgs lib;
    inputs = consumer.dotfiles;
    hostPlatform = lib.systems.elaborate "x86_64-linux";
  };
  inherit (registry.herdr) agent package;
in
{
  testDownstreamCanReplaceGroupedBinaryAndSource = {
    expr = {
      binary = toString package.src;
      supported = builtins.elem "x86_64-linux" package.meta.platforms;
      plugin = agent.plugin.name;
    };
    expected = {
      binary = toString consumer.checkout;
      supported = true;
      plugin = "herdr-agent-plugin-0.0.0+unversioned";
    };
  };
}
