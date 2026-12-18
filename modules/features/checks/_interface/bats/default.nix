{
  ciCheck,
  files,
  lib,
  pkgs,
  publicApps,
  repoRoot,
  subjects,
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
      subjects
      username
      ;
  };
  descriptorFiles = files.descriptors [
    "bats-fragment.nix"
    "bats-shard.nix"
  ];
  mkFragment =
    {
      group,
      testFiles,
      sourceFiles ? [ ],
      nativeBuildInputs ? [ ],
      environment ? { },
    }:
    {
      inherit
        group
        testFiles
        sourceFiles
        nativeBuildInputs
        environment
        ;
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
    else if builtins.isString (descriptor.group or null) then
      mkFragment descriptor
    else
      throw "${toString source} must declare a Bats group";
  descriptors = builtins.partition (descriptor: descriptor ? group) (
    map loadDescriptor descriptorFiles
  );
  groups = import ../../_data/bats/catalog.nix;
  fragments = builtins.groupBy (entry: entry.group) descriptors.right;
  unknownGroups = lib.subtractLists (builtins.attrNames groups) (builtins.attrNames fragments);
  duplicates = import ../../../../_lib/duplicate-names.nix { inherit lib; };
  mergeGroup =
    id: group:
    let
      members = fragments.${id} or [ ];
      environments = map (member: member.environment) members;
      duplicateEnvironmentNames = duplicates (lib.concatMap builtins.attrNames environments);
    in
    if duplicateEnvironmentNames != [ ] then
      throw "Bats fixture environment names have multiple owners: ${builtins.toJSON duplicateEnvironmentNames}"
    else
      group
      // {
        nativeBuildInputs = lib.concatMap (member: member.nativeBuildInputs) members;
        environment = lib.mergeAttrsList environments;
        testFiles = lib.concatMap (member: member.testFiles) members;
        sourceFiles = lib.concatMap (member: member.sourceFiles) members ++ [
          "modules/features/checks/_interface/bats/test-helper.bash"
        ];
        platformPredicate = _platform: true;
      };
  catalog = descriptors.wrong ++ lib.mapAttrsToList mergeGroup groups;
  catalogValidation =
    if unknownGroups != [ ] then
      throw "Unknown Bats descriptor groups: ${builtins.toJSON unknownGroups}"
    else
      (import ../../_lib/bats/validate-catalog.nix { inherit lib; }) {
        discoveredFiles = files.batsFiles;
        reservedNames = [ "bats-tests" ];
        shards = catalog;
      };
  harness = import ../../_lib/bats/harness.nix {
    inherit lib pkgs repoRoot;
  };
  applicableShards = builtins.filter (
    shard: shard.platformPredicate pkgs.stdenv.hostPlatform
  ) catalog;
  shardEntries = map (shard: {
    inherit (shard) name;
    targets = shard.ciTargets or (ciCheck.targets.both "rust-and-bats");
    path = harness (
      removeAttrs shard [
        "ciTargets"
        "platformPredicate"
      ]
    );
  }) applicableShards;
  shardChecks = lib.listToAttrs (
    map (entry: lib.nameValuePair entry.name (ciCheck.buildEntry entry.targets entry.path)) shardEntries
  );
  # The aggregate contains a Linux-only policy shard; portable shards are
  # already built individually on Darwin, so a fake Darwin aggregate adds no signal.
  aggregate = ciCheck.buildEntry (ciCheck.targets.linux "rust-and-bats") (
    pkgs.linkFarm "bats-tests" (map (entry: { inherit (entry) name path; }) shardEntries)
  );
in
{
  producer = ciCheck.mkBuildProducer {
    owner = "Bats checks";
    entries = builtins.seq catalogValidation (shardChecks // { bats-tests = aggregate; });
  };
}
