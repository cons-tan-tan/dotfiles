{
  ciCheck,
  files,
  lib,
  pkgs,
  publicApps,
  repoRoot,
  rustChecks,
  username,
}:
let
  descriptorContext = {
    inherit
      ciCheck
      lib
      pkgs
      publicApps
      repoRoot
      rustChecks
      username
      ;
  };
  descriptorFiles = files.descriptors [
    "bats-fragment.nix"
    "bats-shard.nix"
  ];
  harness = import ../../_lib/bats/harness.nix {
    inherit lib pkgs repoRoot;
  };
  mkFragment =
    source:
    {
      group,
      testFiles,
      sourceFiles ? [ ],
      nativeBuildInputs ? [ ],
      environment ? { },
    }:
    let
      relative = lib.removePrefix "${toString repoRoot}/modules/features/" (toString source);
      owner = lib.removeSuffix "/_tests" (dirOf relative);
    in
    {
      inherit group testFiles;
      link = {
        # Keep the path distinct even when two owners share a flattened name.
        name = relative;
        path = harness {
          name = "bats-" + lib.replaceStrings [ "/" ] [ "-" ] owner;
          inherit environment nativeBuildInputs testFiles;
          sourceFiles = sourceFiles ++ [ "modules/features/checks/_interface/bats/test-helper.bash" ];
        };
      };
    };
  loadDescriptor =
    source:
    let
      descriptor = import ../../_lib/call-descriptor.nix {
        inherit source;
        context = descriptorContext;
        kind = "Bats descriptor";
      };
    in
    if !builtins.isAttrs descriptor then
      throw "Bats descriptor ${toString source} must be an attribute set"
    else if baseNameOf source == "bats-shard.nix" then
      if descriptor ? group then
        throw "${toString source} must declare a standalone Bats shard"
      else
        descriptor
        // {
          check = harness (
            removeAttrs descriptor [
              "ciTargets"
              "enabled"
            ]
          );
        }
    else if builtins.isString (descriptor.group or null) then
      mkFragment source descriptor
    else
      throw "${toString source} must declare a Bats group";
  descriptors = builtins.partition (descriptor: descriptor ? group) (
    map loadDescriptor descriptorFiles
  );
  groups = import ../../_data/bats/catalog.nix;
  fragments = builtins.groupBy (entry: entry.group) descriptors.right;
  unknownGroups = lib.subtractLists (builtins.attrNames groups) (builtins.attrNames fragments);
  groupShard =
    id: group:
    let
      members = fragments.${id};
      testFiles = lib.concatMap (member: member.testFiles) members;
    in
    group
    // {
      inherit testFiles;
      check = (pkgs.linkFarm group.name (map (member: member.link) members)).overrideAttrs (old: {
        passthru = old.passthru // {
          inherit testFiles;
        };
      });
    };
  defaults.ciTargets = ciCheck.targets.both "rust-and-bats";
  catalog = map (shard: defaults // shard) (
    descriptors.wrong ++ lib.mapAttrsToList groupShard groups
  );
  catalogValidation =
    if unknownGroups != [ ] then
      throw "Unknown Bats descriptor groups: ${builtins.toJSON unknownGroups}"
    else
      (import ../../_lib/bats/validate-catalog.nix { inherit lib; }) {
        discoveredFiles = files.batsFiles;
        reservedNames = [ "bats-tests" ];
        shards = catalog;
      };
  applicableShards = builtins.filter (ciCheck.isEnabledOn pkgs.stdenv.hostPlatform.system) catalog;
  shardChecks = lib.genAttrs' applicableShards (
    shard: lib.nameValuePair shard.name (ciCheck.buildEntry shard.ciTargets shard.check)
  );
  # The aggregate contains a Linux-only policy shard; portable shards are
  # already built individually on Darwin, so a fake Darwin aggregate adds no signal.
  aggregate = ciCheck.buildEntry (ciCheck.targets.linux "rust-and-bats") (
    pkgs.linkFarm "bats-tests" (lib.mapAttrs (_: entry: entry.value) shardChecks)
  );
in
ciCheck.mkBuildProducer {
  owner = "Bats checks";
  entries = builtins.seq catalogValidation (shardChecks // { bats-tests = aggregate; });
}
