{
  ciCheck,
  currentTargets,
  descriptors,
  flake,
  inputs,
  lib,
  pkgs,
  repoRoot,
  username,
}:
let
  descriptorContext = {
    repositoryHome =
      if pkgs.stdenv.hostPlatform.isDarwin then
        flake.darwinConfigurations.${currentTargets.darwin}.config.home-manager.users.${username}
      else
        flake.homeConfigurations.${currentTargets.home.linux}.config;
    inherit
      ciCheck
      currentTargets
      flake
      inputs
      lib
      pkgs
      repoRoot
      username
      ;
  };
  descriptorFiles = descriptors [ "manual-check.nix" ];
  checks = map (
    path:
    let
      descriptor = import ../_lib/call-descriptor.nix {
        context = descriptorContext;
        source = path;
        kind = "manual check";
      };
    in
    if
      builtins.isAttrs descriptor
      &&
        builtins.attrNames descriptor == [
          "artifacts"
          "buildEntries"
          "owner"
        ]
      && builtins.isString descriptor.owner
      && builtins.isList descriptor.artifacts
      && builtins.isAttrs descriptor.buildEntries
    then
      descriptor
    else
      throw "${toString path} must declare exactly owner, artifacts, and buildEntries"
  ) descriptorFiles;
  artifacts = lib.concatMap (descriptor: descriptor.artifacts) checks;
  invalidArtifactMessage = "Manual check descriptors contain invalid artifacts";
  invalidArtifacts = builtins.filter (
    artifact:
    !builtins.isAttrs artifact
    ||
      builtins.attrNames artifact != [
        "name"
        "path"
      ]
    || !builtins.isString artifact.name
    || artifact.name == ""
  ) artifacts;
  duplicates = import ../../../_lib/duplicate-names.nix { inherit lib; };
  duplicateArtifactNames = duplicates (map (artifact: artifact.name) artifacts);
  descriptorValidation =
    if descriptorFiles == [ ] then
      throw "No Feature-owned manual checks were discovered"
    else if invalidArtifacts != [ ] then
      throw invalidArtifactMessage
    else if duplicateArtifactNames != [ ] then
      throw "Manual check artifact names have multiple owners: ${builtins.toJSON duplicateArtifactNames}"
    else
      null;
  descriptorProducers = map (
    descriptor:
    ciCheck.mkBuildProducer {
      inherit (descriptor) owner;
      entries = descriptor.buildEntries;
    }
  ) checks;
  packageSmokeProducer = ciCheck.mkBuildProducer {
    owner = "Feature-owned package smoke checks";
    entries.package-smoke-tests = ciCheck.buildEntry (ciCheck.targets.both "package-smoke") (
      if builtins.all (artifact: lib.isDerivation artifact.path) artifacts then
        pkgs.linkFarm "package-smoke-tests" artifacts
      else
        throw invalidArtifactMessage
    );
  };
in
builtins.seq descriptorValidation (
  [
    (import ../_tests/repository-quality.nix {
      inherit
        ciCheck
        lib
        pkgs
        repoRoot
        ;
    })
  ]
  ++ descriptorProducers
  ++ [ packageSmokeProducer ]
)
