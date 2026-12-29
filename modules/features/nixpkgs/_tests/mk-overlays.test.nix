{ pkgs }:
let
  watchexecPin = (import ../../development/watchexec/_interface.nix).pin;
in
{
  testDarwinOnlyOverlaysMatchPlatform = {
    expr = {
      brewCasks = pkgs ? brewCasks;
      pinnedWatchexec =
        pkgs.watchexec.version == watchexecPin.version
        && builtins.elem pkgs.lib.sourceTypes.binaryNativeCode (
          pkgs.watchexec.meta.sourceProvenance or [ ]
        );
    };
    expected = {
      brewCasks = pkgs.stdenv.hostPlatform.isDarwin;
      pinnedWatchexec = pkgs.stdenv.hostPlatform.isDarwin;
    };
  };
}
