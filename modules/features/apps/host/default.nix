{ config, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    let
      inherit (pkgs) lib;
      inherit (lib) escapeShellArg;
      targets = config.dotfiles.targets.${system};
      isLinux = pkgs.stdenv.hostPlatform.isLinux;
      appSet = import ../_interface/app-set.nix { inherit lib; };
      nhPackageSources = import ../../nix/lifecycle/_interface/package-sources.nix;
      nhCleanupSystemd = pkgs.callPackage nhPackageSources.cleanupSystemd {
        homedir = targets.linuxHomedir;
        inherit (targets) username;
      };

      # Bootstrap from the current checkout even before the first Home Manager
      # activation or when the login session points at a different checkout.
      hostScript =
        action:
        pkgs.writeShellApplication {
          name = "host-${action}";
          runtimeInputs = [ pkgs.nh ];
          text =
            if isLinux then
              ''
                readonly HOST_ACTION=${action}
                readonly HM_TARGET_WSL=${escapeShellArg targets.home.wsl}
                readonly HM_TARGET_LINUX=${escapeShellArg targets.home.linux}
                readonly NIXOS_TARGET=${escapeShellArg targets.nixosWsl}
              ''
              + lib.optionalString (action == "switch") ''
                readonly NH_CLEANUP_SYSTEMD_INSTALLER=${lib.getExe' nhCleanupSystemd "install-nh-cleanup-systemd"}
              ''
              + builtins.readFile ./_scripts/linux-host.sh
            else
              ''
                exec nh darwin ${action} ${escapeShellArg ".#${targets.darwin}"} "$@"
              '';
        };

      apps = appSet.mkAppSet {
        entries = {
          build = {
            description = "Build the host configuration without activating it";
            script = hostScript "build";
          };
          switch = {
            description = "Build and activate the host configuration";
            script = hostScript "switch";
          };
        }
        // lib.optionalAttrs isLinux {
          apply-winget = {
            description = "Apply the WinGet DSC configuration on the Windows host (WSL only)";
            script = pkgs.writeShellApplication {
              name = "apply-winget";
              text = ''
                export APPLY_WINGET_WINDOWS_HOMEDIR=${escapeShellArg targets.windows.homedir}
                ${builtins.readFile ./_scripts/apply-winget.sh}
              '';
            };
          };
        };
      };
    in
    {
      inherit (apps) apps;
      dotfiles.appValidationSets = [ apps.validationsByName ];
    };
}
