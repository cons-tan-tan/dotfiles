_: {
  flake.modules.darwin.platform-darwin = {
    key = __curPos.file + "#darwin.platform-darwin";
    # Determinate Nix owns the daemon and /etc/nix configuration.
    nix.enable = false;
    system.stateVersion = 5;
  };
}
