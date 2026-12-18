{
  configurationTargets,
  darwinConfigurations,
  homeConfigurations,
  lib,
  nixosConfigurations,
  pkgs,
}:
let
  linuxTargets = [
    configurationTargets.x86_64-linux
    configurationTargets.aarch64-linux
  ];
  darwin = configurationTargets.aarch64-darwin;
  standaloneSubjects = lib.listToAttrs (
    lib.concatMap (
      target:
      map
        (environment: {
          name = "home:${target.home.${environment}}";
          value = {
            name = target.home.${environment};
            context = target.contexts.home.${environment};
          };
        })
        [
          "linux"
          "wsl"
        ]
    ) linuxTargets
  );
  standaloneActual = lib.mapAttrs (
    _: subject:
    if !(builtins.hasAttr subject.name homeConfigurations) then
      { exists = false; }
    else
      let
        configuration = homeConfigurations.${subject.name};
        home = configuration.config.home or { };
        activationPackage = configuration.activationPackage or null;
        activationPackageIsDerivation = lib.isDerivation activationPackage;
      in
      {
        exists = true;
        activationPackage = activationPackageIsDerivation;
        activationSystem = if activationPackageIsDerivation then activationPackage.system or null else null;
        username = home.username or null;
        homeDirectory = home.homeDirectory or null;
      }
  ) standaloneSubjects;
  standaloneExpected = lib.mapAttrs (_: subject: {
    exists = true;
    activationPackage = true;
    activationSystem = subject.context.system;
    username = subject.context.username;
    homeDirectory = subject.context.homedir;
  }) standaloneSubjects;

  hostActual =
    configurations: name: username:
    if !(builtins.hasAttr name configurations) then
      { exists = false; }
    else
      let
        configuration = configurations.${name};
        config = configuration.config or { };
        users = config.home-manager.users or { };
      in
      if !(builtins.hasAttr username users) then
        {
          exists = true;
          homeExists = false;
        }
      else
        let
          home = users.${username}.home or { };
        in
        {
          exists = true;
          homeExists = true;
          system = configuration.pkgs.stdenv.hostPlatform.system or null;
          backupFileExtension = config.home-manager.backupFileExtension or null;
          username = home.username or null;
          homeDirectory = home.homeDirectory or null;
        };
  hostExpected = context: {
    exists = true;
    homeExists = true;
    inherit (context) system username;
    backupFileExtension = "hm-backup";
    homeDirectory = context.homedir;
  };
  nixosSubjects = lib.listToAttrs (
    map (target: lib.nameValuePair "nixos:${target.nixosWsl}" target) linuxTargets
  );
  actual = {
    standalone = standaloneActual;
    nixos = lib.mapAttrs (
      _: target: hostActual nixosConfigurations target.nixosWsl target.username
    ) nixosSubjects;
    darwin = hostActual darwinConfigurations darwin.darwin darwin.username;
  };
  expected = {
    standalone = standaloneExpected;
    nixos = lib.mapAttrs (_: target: hostExpected target.contexts.nixosWsl) nixosSubjects;
    darwin = hostExpected darwin.contexts.darwin;
  };
in
assert lib.assertMsg (actual == expected) ''
  Configuration ownership contract mismatch:
  expected ${builtins.toJSON expected}
  actual ${builtins.toJSON actual}
'';
pkgs.runCommand "configuration-ownership-contract" { } ''touch "$out"''
