_: {
  flake.modules.nixos.platform-wsl-docker = {
    key = __curPos.file + "#nixos.platform-wsl-docker";
    virtualisation.docker = {
      enable = true;
      enableOnBoot = true;
      daemon.settings.builder.gc = {
        enabled = true;
        policy = [
          {
            # The Docker driver reads the cache age from a prune filter.
            filter = [ "until=168h" ];
            reservedSpace = "4GB";
            maxUsedSpace = "8GB";
          }
          {
            all = true;
            reservedSpace = "4GB";
            maxUsedSpace = "12GB";
          }
        ];
      };
    };
  };
}
