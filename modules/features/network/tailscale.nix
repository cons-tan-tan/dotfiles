{
  flake.modules.darwin.network-tailscale = {
    key = __curPos.file + "#darwin.network-tailscale";
    homebrew.casks = [ "tailscale-app" ];
  };
}
