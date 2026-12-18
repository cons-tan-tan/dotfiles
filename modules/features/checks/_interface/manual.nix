{
  ciCheck,
  currentTargets,
  flake,
  inputs,
  lib,
  pkgs,
  repoRoot,
  subjects,
  username,
}:
let
  featuresRoot = ../..;
  descriptorContext = {
    inherit
      ciCheck
      currentTargets
      flake
      inputs
      lib
      pkgs
      repoRoot
      subjects
      username
      ;
  };
  descriptorFiles = lib.sort builtins.lessThan (
    builtins.filter (
      path: baseNameOf path == "manual-check.nix" && lib.hasInfix "/_tests/" (toString path)
    ) (lib.filesystem.listFilesRecursive featuresRoot)
  );
  descriptors = map (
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
  artifacts = lib.concatMap (descriptor: descriptor.artifacts) descriptors;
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
    || !lib.isDerivation artifact.path
  ) artifacts;
  duplicates = import ../../../_lib/duplicate-names.nix { inherit lib; };
  duplicateArtifactNames = duplicates (map (artifact: artifact.name) artifacts);
  descriptorValidation =
    if descriptorFiles == [ ] then
      throw "No Feature-owned manual checks were discovered"
    else if invalidArtifacts != [ ] then
      throw "Manual check descriptors contain invalid artifacts"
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
  ) descriptors;
  packageSmokeProducer = ciCheck.mkBuildProducer {
    owner = "Feature-owned package smoke checks";
    entries.package-smoke-tests = ciCheck.buildEntry (ciCheck.targets.both "package-smoke") (
      pkgs.linkFarm "package-smoke-tests" artifacts
    );
  };
in
{
  producers = builtins.seq descriptorValidation (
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
  );
}
