{
  homeManager,
  inputs,
  lib,
}:
let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  contextModule =
    (import ../../../platform/context.nix { inherit lib; }).flake.modules.homeManager.platform-context;
  nhModule =
    (import ../default.nix {
      config = { };
      inherit inputs;
    }).flake.modules.homeManager.nix-lifecycle;
  evaluate =
    {
      environment,
      osConfig,
      standalone,
    }:
    (homeManager.lib.homeManagerConfiguration {
      inherit pkgs;
      extraSpecialArgs = { inherit osConfig; };
      modules = [
        contextModule
        nhModule
        {
          dotfiles.platform = {
            inherit environment standalone;
            source = "/source/test";
            windows = lib.optionalAttrs (environment == "wsl") {
              enable = true;
              username = "test-win";
              homedir = "/mnt/c/Users/test-win";
            };
          };
          home = {
            username = "test";
            homeDirectory = "/home/test";
            stateVersion = "25.11";
          };
        }
      ];
    }).config;
  cleanupOwnership =
    settings:
    let
      config = evaluate settings;
    in
    {
      clean = config.programs.nh.clean.enable;
      service = config.systemd.user.services ? nh-clean;
      resultRoots = config.systemd.user.services ? nh-clean-result-roots;
    };
  enabled = {
    clean = true;
    service = true;
    resultRoots = true;
  };
  disabled = {
    clean = false;
    service = false;
    resultRoots = false;
  };
in
{
  testCleanupOwnershipDoesNotDependOnOsConfigPresence = {
    expr = {
      standaloneLinuxWithOsConfig = cleanupOwnership {
        environment = "linux";
        osConfig = { };
        standalone = true;
      };
      integratedLinuxWithOsConfig = cleanupOwnership {
        environment = "linux";
        osConfig = { };
        standalone = false;
      };
      integratedWslWithoutOsConfig = cleanupOwnership {
        environment = "wsl";
        osConfig = null;
        standalone = false;
      };
      standaloneWslWithoutOsConfig = cleanupOwnership {
        environment = "wsl";
        osConfig = null;
        standalone = true;
      };
    };
    expected = {
      standaloneLinuxWithOsConfig = enabled;
      integratedLinuxWithOsConfig = disabled;
      integratedWslWithoutOsConfig = disabled;
      standaloneWslWithoutOsConfig = disabled;
    };
  };
}
