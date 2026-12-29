let
  agentOverlays = import ../../agents/_interface/overlays.nix;
  localPackageRegistry = import ../_registry.nix;
  mozuku = import ../../development/mozuku/_interface.nix;
  watchexec = import ../../development/watchexec/_interface.nix;
  mkOverlays =
    { inputs, system }:
    let
      inherit (inputs.nixpkgs) lib;
    in
    [
      (mozuku.overlay { inherit inputs; })
      (agentOverlays.llmAgents inputs.llm-agents)
      (import ../_overlays/local-packages.nix {
        inherit inputs;
        registry = localPackageRegistry;
      })
      watchexec.overlay
    ]
    ++ lib.optional (lib.hasSuffix "-darwin" system) inputs.brew-nix.overlays.default;
in
{
  inherit mkOverlays;

  mkPkgs = args: import ../_lib/mk-pkgs.nix (args // { inherit mkOverlays; });
}
