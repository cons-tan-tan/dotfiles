_: {
  flake.modules.darwin.platform-darwin = {
    key = __curPos.file + "#darwin.platform-darwin";
    security.pam.services.sudo_local = {
      touchIdAuth = true;
      # Reattach sudo to the GUI session when launched from Herdr's background server.
      reattach = true;
    };
  };
}
