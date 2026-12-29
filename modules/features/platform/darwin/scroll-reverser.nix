{
  flake.modules.darwin.platform-darwin-scroll-reverser = {
    key = __curPos.file + "#darwin.platform-darwin-scroll-reverser";
    homebrew.casks = [ "scroll-reverser" ];
  };
}
