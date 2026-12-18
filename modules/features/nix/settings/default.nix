{
  config,
  ...
}:
let
  cache = import ./_interface;
  mkSettings = import ./_interface/custom-settings.nix;
in
{
  flake-file.nixConfig = {
    extra-substituters = [ "https://cache.nixos.org" ] ++ cache.substituters;
    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    ]
    ++ cache.trustedPublicKeys;
  };

  flake.modules.nixos.nix-settings-wsl =
    { config, lib, ... }:
    {
      key = "modules/features/nix/settings/default.nix#nixos.nix-settings-wsl";

      nix.settings =
        (mkSettings {
          inherit lib;
          username = config.wsl.defaultUser;
        }).settings
        // {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
        };
    };

  perSystem =
    { pkgs, system, ... }:
    let
      appSet = import ./_interface/app-set.nix {
        inherit pkgs;
        username = config.dotfiles.targets.${system}.username;
      };
    in
    {
      inherit (appSet) apps;
      dotfiles.appValidationSets = [ appSet.validationsByName ];
    };
}
