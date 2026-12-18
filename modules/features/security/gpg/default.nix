{ config, ... }:
let
  inherit (import ./_data/gpg.nix) cacheTtl sshKeygrips;
in
{
  flake.modules.homeManager.security-gpg =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      windowsDir = "AppData/Roaming/gnupg";
      agent = pkgs.writeText "windows-gpg-agent.conf" ''
        default-cache-ttl ${toString cacheTtl}
        max-cache-ttl ${toString cacheTtl}
        enable-ssh-support
        pinentry-program C:/Program Files/Gpg4win/bin/pinentry.exe
      '';
      gpgConfig = pkgs.writeText "windows-gpg.conf" ''
        use-agent
      '';
      sshcontrol = pkgs.writeText "windows-sshcontrol" (lib.concatStringsSep "\n" sshKeygrips);
    in
    {
      key = "modules/features/security/gpg/default.nix#homeManager.security-gpg";
      programs.gpg = {
        enable = true;
        package = pkgs.gnupg;
      };
      services.gpg-agent = {
        enable = true;
        enableSshSupport = true;
        defaultCacheTtl = cacheTtl;
        maxCacheTtl = cacheTtl;
        sshKeys = sshKeygrips;
      };

      dotfiles.windows.deployments = lib.mkIf config.dotfiles.platform.windows.enable {
        gpg = {
          directories = [ windowsDir ];
          files = [
            {
              source = toString agent;
              destination = "${windowsDir}/gpg-agent.conf";
            }
            {
              source = toString gpgConfig;
              destination = "${windowsDir}/gpg.conf";
            }
            {
              source = toString sshcontrol;
              destination = "${windowsDir}/sshcontrol";
            }
          ];
        };
      };

      dotfiles.cliTools = [
        {
          id = "gpg4win";
          winget = {
            packageId = "GnuPG.Gpg4win";
            elevated = true;
            description = "Gpg4win";
          };
        }
      ];
    };

  flake.modules.homeManager.security-gpg-linux = {
    key = "modules/features/security/gpg/default.nix#homeManager.security-gpg-linux";
    imports = [
      config.flake.modules.homeManager.security-gpg
      ({ pkgs, ... }: {
        services.gpg-agent.pinentry.package = pkgs.pinentry-curses;
      })
    ];
  };

  flake.modules.homeManager.security-gpg-wsl = {
    key = "modules/features/security/gpg/default.nix#homeManager.security-gpg-wsl";
    imports = [
      config.flake.modules.homeManager.security-gpg
      (
        { lib, pkgs, ... }:
        {
          services.gpg-agent = {
            pinentry.package = null;
            extraConfig = ''
              pinentry-program /mnt/c/Program Files/Gpg4win/bin/pinentry.exe
            '';
          };
          systemd.user.services.set-SSH_AUTH_SOCK.Service.ExecStart = lib.mkForce (
            lib.getExe pkgs.dotfilesPackages.wsl-set-ssh-auth-sock
          );
        }
      )
    ];
  };

  flake.modules.homeManager.security-gpg-darwin = {
    key = "modules/features/security/gpg/default.nix#homeManager.security-gpg-darwin";
    imports = [
      config.flake.modules.homeManager.security-gpg
      ({ pkgs, ... }: {
        services.gpg-agent.pinentry.package = pkgs.pinentry_mac;
      })
    ];
  };
}
