{
  config,
  inputs,
  lib,
  ...
}:
let
  ciCheck = import ../ci/_interface/check.nix { inherit lib; };
  inherit (config.flake) darwinConfigurations homeConfigurations nixosConfigurations;
in
{
  imports = [ ../ci/_interface/options.nix ];

  perSystem =
    { pkgs, system, ... }:
    let
      targets = config.dotfiles.targets.${system};
      isDarwin = system == "aarch64-darwin";
      isLinux = lib.hasSuffix "-linux" system;
      darwin = darwinConfigurations.${targets.darwin};
      nixos = nixosConfigurations.${targets.nixosWsl}.config;
      homes = lib.mapAttrs (_: name: homeConfigurations.${name}) targets.home;
      claudeSettings = home: home.config.home.file.".claude/settings.json".source;

      evaluationCompleteChecks =
        lib.optionalAttrs (system == "x86_64-linux") {
          configuration-ownership-contract = import ./_tests/configuration-ownership-contract.nix {
            inherit
              darwinConfigurations
              homeConfigurations
              lib
              nixosConfigurations
              pkgs
              ;
            configurationTargets = config.dotfiles.targets;
          };
        }
        // lib.optionalAttrs isDarwin {
          darwin-nh-cleanup-contract = import ../nix/lifecycle/_tests/darwin-cleanup-contract.nix {
            inherit lib pkgs;
            inherit (targets) username;
            inherit (darwin) config;
          };
        };

      build = ciCheck.mkBuildProducer {
        owner = "configuration checks";
        entries =
          lib.optionalAttrs isDarwin {
            darwin-system = ciCheck.buildEntry (ciCheck.targets.darwin "configurations") darwin.system;
          }
          // lib.optionalAttrs isLinux (
            ciCheck.buildEntrySet (ciCheck.targets.linux "configurations") (
              {
                nixos-wsl-system = nixos.system.build.toplevel;
                nixos-wsl-tarball-builder = nixos.system.build.tarballBuilder;
                nixos-wsl-contract = pkgs.linkFarm "nixos-wsl-contract" [
                  {
                    name = "platform";
                    path = import ../platform/wsl/_tests/nixos-contract.nix {
                      inherit lib pkgs;
                      config = nixos;
                    };
                  }
                  {
                    name = "nh-cleanup";
                    path = import ../nix/lifecycle/_tests/nixos-cleanup-contract.nix {
                      inherit lib pkgs;
                      inherit (targets) username;
                      fastNixGc = inputs.fast-nix-gc.packages.${system}.default;
                      config = nixos;
                    };
                  }
                  {
                    name = "nh-home-cleanup";
                    path = import ../nix/lifecycle/_tests/home-cleanup-contract.nix {
                      inherit lib pkgs;
                      inherit (homes) linux wsl;
                    };
                  }
                ];
                claude-userprofile-contract = import ../agents/claude/_tests/userprofile-contract.nix {
                  inherit lib pkgs;
                  expectedUserProfile = targets.contexts.home.wsl.windows.homedir;
                  linuxSettings = claudeSettings homes.linux;
                  wslSettings = claudeSettings homes.wsl;
                };
              }
              // lib.mapAttrs' (
                environment: home: lib.nameValuePair "home-${environment}" home.activationPackage
              ) homes
            )
          );
      };
    in
    {
      inherit (build) checks;
      dotfiles.ci = {
        evaluationCompleteCheckProducers = [
          {
            inherit (build) owner;
            checks = evaluationCompleteChecks;
          }
        ];
        buildRouteProducers = [ { inherit (build) owner routes; } ];
      };
    };
}
