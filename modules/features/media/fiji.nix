{
  flake.modules.darwin.media-fiji = {
    key = __curPos.file + "#darwin.media-fiji";
    homebrew.casks = [ "fiji" ];
  };
}
