_: {
  flake.modules.homeManager.platform-darwin = { config, pkgs, ... }: {
    key = "modules/features/platform/darwin/colima.nix#homeManager.platform-darwin";

    home.packages = [ pkgs.docker-client ];

    services.colima = {
      enable = true;
      profiles.default = {
        isService = true;
        isActive = true;
        logFile = "${config.home.homeDirectory}/Library/Logs/colima.log";
        # Manual `colima start` writes back to the profile.
        mutableSettings = true;
        settings = {
          runtime = "docker";
          vmType = "vz";
          mountType = "virtiofs";
          # An empty list shares $HOME. Omitting mounts disables sharing.
          mounts = [ ];
          cpu = 4;
          memory = 8;
          # Colima creates a zero-byte disk when an existing profile omits its size.
          disk = 100;
        };
      };
    };
  };
}
