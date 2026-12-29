{
  inputs,
  lib,
  files,
}:
{
  hm =
    (lib.evalModules {
      specialArgs = {
        inherit inputs;
        moduleLocation = "home fixture";
      };
      modules = [
        inputs.flake-parts.flakeModules.modules
        {
          options.flake-file = lib.mkOption {
            type = lib.types.attrs;
            default = { };
          };
        }
      ]
      ++ files;
    }).config.flake.modules.homeManager;
  mkHome =
    modules:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        {
          home = {
            username = lib.mkDefault "test";
            homeDirectory = lib.mkDefault "/home/test";
            stateVersion = "25.11";
          };
        }
      ]
      ++ modules;
    };
}
