{ inputs, ... }:
{
  flake.modules.nixos.platform-wsl =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      key = "modules/features/platform/wsl/base.nix#nixos.platform-wsl";

      # Let WSL own WSLInterop. Enabling wsl.interop.register would activate
      # systemd-binfmt, whose bulk flush conflicts with WSL's protected status.
      # https://github.com/microsoft/WSL/pull/40621

      wsl.usbip.enable = true;
      users.users.${config.wsl.defaultUser}.extraGroups = [ "dialout" ];

      nix.channel.enable = false;

      # uv-managed Python and other downloaded ELF binaries need the FHS loader.
      programs.nix-ld.enable = true;

      # Keep a flake snapshot in generated tarballs for recovery before the
      # canonical clone exists.
      wsl.tarball.configPath = inputs.self.outPath;

      wsl.extraBin = [
        # Zed transfers remote extensions through `wsl.exe --exec cp`, which does
        # not load the login shell environment. Expose cp through WSL's /bin set.
        { src = lib.getExe' pkgs.coreutils "cp"; }
      ];

      # WSL never uses Linux VT1. autovt@tty1 otherwise restart-loops and can
      # make a successful switch appear failed.
      # https://github.com/NixOS/nixpkgs/pull/428972
      systemd.targets.getty.wants = lib.mkForce [ ];

      # Restore the hostname and drop user manager retries once microsoft/WSL#40519
      # has been deployed and retested. Shared cgroups can collide across distros
      # with the same UID, and spawning user@.service can briefly return EBUSY.
      # https://github.com/nix-community/NixOS-WSL/issues/888
      # https://github.com/microsoft/WSL/pull/40519
      wsl.wslConf.network.hostname = "";
      systemd.services."user@" = {
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = "250ms";
        };
        startLimitIntervalSec = 5;
        startLimitBurst = 5;
      };

      # Compatibility baseline for newly generated NixOS-WSL images.
      system.stateVersion = "26.05";
    };
}
