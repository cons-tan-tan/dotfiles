{
  flake.modules.homeManager.media-ffmpeg =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.media-ffmpeg";

      home.packages = [ pkgs.ffmpeg ];
    };
}
