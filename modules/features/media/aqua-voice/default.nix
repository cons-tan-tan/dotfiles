{
  flake.modules.homeManager.media-aqua-voice = { pkgs, ... }: {
    key = __curPos.file + "#homeManager.media-aqua-voice";

    home.packages = [ pkgs.brewCasks.aqua-voice ];
  };
}
