{
  config,
  inputs,
  lib,
  ...
}:
let
  username = "constantan";
  windows = {
    enable = true;
    username = "zhouc";
    homedir = "/mnt/c/Users/${windows.username}";
  };
  noWindows = {
    enable = false;
    username = null;
    homedir = null;
  };
  checkout = homedir: "${homedir}/ghq/github.com/cons-tan-tan/dotfiles";
  linuxHomedir = "/home/${username}";
  linuxSource = checkout linuxHomedir;
  hm = config.flake.modules.homeManager;
  inherit (import ./features/nixpkgs/_interface) mkPkgs mkOverlayPlan;
  standaloneModules = {
    linux = hm.linux;
    wsl = hm.standalone-wsl;
  };
  linuxTargets =
    lib.mapAttrs
      (
        system: nixosWsl:
        let
          arch = lib.removeSuffix "-linux" system;
          home = lib.mapAttrs (environment: _: "${username}@${environment}-${arch}") standaloneModules;
          context = environment: outputName: standalone: {
            inherit
              system
              environment
              outputName
              standalone
              username
              ;
            homedir = linuxHomedir;
            source = if standalone then linuxSource else toString inputs.self.outPath;
            windows = if environment == "wsl" then windows else noWindows;
          };
        in
        {
          inherit
            nixosWsl
            home
            username
            linuxHomedir
            windows
            ;
          contexts = {
            nixosWsl = context "wsl" nixosWsl false;
            home = lib.mapAttrs (env: name: context env name true) home;
          };
        }
      )
      {
        x86_64-linux = "wsl";
        aarch64-linux = "wsl-aarch64";
      };
  darwinContext = {
    system = "aarch64-darwin";
    environment = "darwin";
    outputName = "constantan";
    inherit username;
    homedir = "/Users/${username}";
    source = checkout darwinContext.homedir;
    standalone = false;
    windows = noWindows;
  };
  homeIdentity = context: {
    home = {
      inherit (context) username;
      homeDirectory = context.homedir;
    };
    dotfiles.platform = {
      inherit (context)
        environment
        source
        standalone
        windows
        ;
    };
  };
  # Integrated Home Manager shares the host package set. Keep allowances tied
  # to the selected user features instead of enabling every unfree package.
  hostPackages = system: { config, ... }: {
    nixpkgs.overlays = (mkOverlayPlan { inherit inputs system; }).overlays;
    nixpkgs.config.allowUnfreePredicate =
      package:
      lib.elem (lib.getName package) config.home-manager.users.${username}.dotfiles.unfreePackages;
  };
  nixosConfiguration =
    context:
    inputs.nixpkgs.lib.nixosSystem {
      inherit (context) system;
      modules = [
        inputs.nixos-wsl.nixosModules.default
        inputs.home-manager.nixosModules.home-manager
        config.flake.modules.nixos.wsl
        (hostPackages context.system)
        ({ pkgs, ... }: {
          networking.hostName = context.outputName;
          wsl = {
            enable = true;
            defaultUser = username;
          };
          programs.zsh.enable = true;
          users.users.${username} = {
            name = username;
            home = linuxHomedir;
            isNormalUser = true;
            shell = pkgs.zsh;
            linger = true;
            extraGroups = [ "docker" ];
          };
          home-manager.users.${username} = {
            imports = [
              hm.wsl
              (homeIdentity context)
            ];
            # WSL supplies the Windows hostname. Rebuild the checkout, not the
            # deployed snapshot used by the dotfiles registry on NixOS.
            programs.nh.osFlake = "${linuxSource}#${context.outputName}";
          };
        })
      ];
    };
  standaloneHome =
    context:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = mkPkgs { inherit inputs; } context.system;
      modules = [
        standaloneModules.${context.environment}
        (homeIdentity context)
        ({ config, ... }: {
          programs.nh.homeFlake = "${context.source}#${context.outputName}";
          home.backupFileExtension = "hm-backup";
          nixpkgs.config.allowUnfreePredicate =
            package: lib.elem (lib.getName package) config.dotfiles.unfreePackages;
        })
      ];
    };
in
{
  options.dotfiles.targets = lib.mkOption {
    type = lib.types.attrsOf lib.types.raw;
    readOnly = true;
    internal = true;
    description = "Configuration names and platform metadata used by local commands and checks.";
  };
  config = {
    dotfiles.targets = linuxTargets // {
      ${darwinContext.system} = {
        darwin = darwinContext.outputName;
        inherit (darwinContext) username windows;
        contexts.darwin = darwinContext;
      };
    };
    flake = {
      nixosConfigurations = lib.mapAttrs' (
        _: target: lib.nameValuePair target.nixosWsl (nixosConfiguration target.contexts.nixosWsl)
      ) linuxTargets;
      homeConfigurations = lib.concatMapAttrs (
        _: target:
        lib.mapAttrs' (
          _: context: lib.nameValuePair context.outputName (standaloneHome context)
        ) target.contexts.home
      ) linuxTargets;
      darwinConfigurations.${darwinContext.outputName} = inputs.darwin.lib.darwinSystem {
        inherit (darwinContext) system;
        modules = [
          inputs.home-manager.darwinModules.home-manager
          config.flake.modules.darwin.workstation
          (hostPackages darwinContext.system)
          ({ pkgs, ... }: {
            networking.hostName = darwinContext.outputName;
            system.primaryUser = username;
            programs.zsh.enable = true;
            users.users.${username} = {
              name = username;
              home = darwinContext.homedir;
              shell = pkgs.zsh;
            };
            home-manager.users.${username} = {
              imports = [
                hm.darwin
                (homeIdentity darwinContext)
              ];
              programs.nh.darwinFlake = "${darwinContext.source}#${darwinContext.outputName}";
            };
          })
        ];
      };
    };
  };
}
