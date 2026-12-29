let
  agentOverlays = import ../../agents/_interface/overlays.nix;
  localPackageRegistry = import ../_registry.nix;
  mozuku = import ../../development/mozuku/_interface.nix;
  watchexec = import ../../development/watchexec/_interface.nix;
  mkOverlayPlan =
    { inputs, system }:
    import ./overlay-plan.nix {
      inherit inputs localPackageRegistry;
      llmAgentsOverlay = agentOverlays.llmAgents;
      mozukuOverlay = mozuku.overlay;
      watchexecOverlay = watchexec.overlay;
    } system;
in
{
  inherit mkOverlayPlan;

  mkPkgs =
    args:
    import ../_lib/mk-pkgs.nix (
      args
      // {
        inherit mkOverlayPlan;
      }
    );
}
