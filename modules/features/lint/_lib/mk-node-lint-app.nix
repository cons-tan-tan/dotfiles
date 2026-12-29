{ pkgs }:
{
  contract,
  description,
  runnerText,
  validate,
}:
let
  inherit (pkgs) lib;
  inherit (contract) binName nodeDir packageName;
  manifest = lib.importJSON (nodeDir + "/package.json");
  lock = lib.importJSON (nodeDir + "/package-lock.json");
  lockedPackage = lock.packages."node_modules/${packageName}";
  nodeModules = pkgs.importNpmLock.buildNodeModules {
    package = manifest;
    packageLock = lock;
    inherit (pkgs) nodejs;
    derivationArgs = {
      pname = "${binName}-node-modules";
      inherit (manifest) version;
    };
  };
  engine = pkgs.writeShellApplication {
    name = "${binName}-engine";
    text = ''
      export NODE_PATH="${nodeModules}/node_modules''${NODE_PATH:+:$NODE_PATH}"
      exec ${pkgs.nodejs}/bin/node \
        "${nodeModules}/node_modules/${packageName}/${contract.entry}" \
        "$@"
    '';
  };
  productionLintExecutable = lib.getExe engine;
  mkRunner =
    lintExecutable:
    let
      text = ''
        # Direct interpolation keeps Nix path context so both dependencies enter
        # the runtime closure. These values are store paths and safe to quote.
      ''
      + runnerText lintExecutable;
    in
    {
      dependencyContext = builtins.getContext text;
      package = pkgs.writeShellApplication {
        name = "${binName}-run";
        inherit text;
      };
    };
  productionRunner = mkRunner productionLintExecutable;
in
{
  app = {
    type = "app";
    meta = { inherit description; };
    program = lib.getExe productionRunner.package;
  };
  validation =
    assert manifest.dependencies == lock.packages."".dependencies;
    assert builtins.hasAttr packageName manifest.dependencies;
    assert (lockedPackage.bin.${binName} or null) == contract.entry;
    validate {
      inherit
        contract
        mkRunner
        pkgs
        productionLintExecutable
        productionRunner
        ;
    };
}
