{
  flake.modules.homeManager.platform-wsl =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      windows = config.dotfiles.platform.windows;
      script = "Documents/PowerShell/Compact-WslDisk.ps1";
    in
    {
      key = "modules/features/platform/wsl/compact.nix#homeManager.platform-wsl";
      config = lib.mkIf windows.enable {
        dotfiles.windows.deployments.wsl-compact.files = [
          {
            source = toString ./_scripts/Compact-WslDisk.ps1;
            destination = script;
          }
        ];
        home.packages = [
          (pkgs.writeShellApplication {
            name = "wsl-compact";
            text = ''
              script=${lib.escapeShellArg "${windows.homedir}/${script}"}
              ${builtins.readFile ./_scripts/wsl-compact.sh}
            '';
          })
        ];
      };
    };
}
