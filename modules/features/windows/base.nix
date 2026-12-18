{
  flake.modules.homeManager.windows-base = {
    key = "modules/features/windows/base.nix#homeManager.windows-base";
    imports = [
      (
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          windows = config.dotfiles.platform.windows;
          deploy = import ./_interface/deploy.nix { inherit lib pkgs; };
        in
        {
          home.activation = lib.mkIf windows.enable (
            deploy.mkActivations {
              root = windows.homedir;
              inherit (config.dotfiles.windows) deployments staticResources;
            }
          );
        }
      )
    ];
    dotfiles.cliTools = [
      {
        id = "op-cli";
        winget = {
          packageId = "AgileBits.1Password.CLI";
          description = "1Password CLI";
        };
      }
      {
        id = "wt";
        winget = {
          packageId = "Microsoft.WindowsTerminal";
          description = "Windows Terminal";
        };
      }
      {
        id = "pwsh";
        winget = {
          packageId = "Microsoft.PowerShell";
          description = "PowerShell 7";
        };
      }
    ];
  };
}
