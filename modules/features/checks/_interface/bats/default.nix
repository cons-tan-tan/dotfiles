{
  ciCheck,
  lib,
  pkgs,
  publicApps,
  repoRoot,
  subjects,
  username,
}:
let
  featuresRoot = ../../..;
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
  descriptorFiles = lib.sort builtins.lessThan (
    builtins.filter (
      path:
      lib.hasInfix "/_tests/" (toString path)
      && builtins.elem (baseNameOf path) [
        "bats-fragment.nix"
        "bats-shard.nix"
      ]
    ) (lib.filesystem.listFilesRecursive featuresRoot)
  );
  callDescriptor =
    source:
    import ../../_lib/call-descriptor.nix {
      inherit source;
      context = descriptorContext;
      kind = "Bats descriptor";
    };
  loadDescriptor =
    path:
    if baseNameOf path == "bats-fragment.nix" then
      let
        descriptor = callDescriptor path;
      in
      if
        builtins.isAttrs descriptor
        &&
          builtins.attrNames descriptor == [
            "fixture"
            "group"
            "shard"
          ]
        && builtins.isString descriptor.group
      then
        descriptor
      else
        throw "${toString path} must declare exactly group, fixture, and shard"
    else
      let
        fixturePath = dirOf path + "/bats-fixture.nix";
        shard = callDescriptor path;
      in
      if !builtins.pathExists fixturePath then
        throw "${toString path} requires a sibling bats-fixture.nix"
      else if !builtins.isAttrs shard then
        throw "${toString path} must declare a Bats shard"
      else
        {
          fixture = callDescriptor fixturePath;
          shard = removeAttrs shard [ "group" ];
        }
        // lib.optionalAttrs (shard ? group) { inherit (shard) group; };
  descriptors = map loadDescriptor descriptorFiles;
  standalone = builtins.filter (descriptor: !(descriptor ? group)) descriptors;
  grouped = builtins.filter (descriptor: descriptor ? group) descriptors;
  groups = import ../../_data/bats/catalog.nix;
  groupNames = map (group: group.fixture) groups;
  unknownGroups = lib.unique (lib.subtractLists groupNames (map (entry: entry.group) grouped));
  fragments = builtins.groupBy (entry: entry.group) grouped;
  duplicates = import ../../../../_lib/duplicate-names.nix { inherit lib; };
  mergeGroup =
    group:
    let
      members = fragments.${group.fixture} or [ ];
      environments = map (member: member.fixture.environment) members;
      duplicateEnvironmentNames = duplicates (lib.concatMap builtins.attrNames environments);
    in
    {
      fixture =
        if duplicateEnvironmentNames != [ ] then
          throw "Bats fixture environment names have multiple owners: ${builtins.toJSON duplicateEnvironmentNames}"
        else
          {
            nativeBuildInputs = lib.concatMap (member: member.fixture.nativeBuildInputs) members;
            environment = lib.mergeAttrsList environments;
            requiredEnvironment = lib.unique (
              lib.concatMap (member: member.fixture.requiredEnvironment) members
            );
          };
      shard = group // {
        testFiles = lib.concatMap (member: member.shard.testFiles) members;
        sourceFiles = lib.concatMap (member: member.shard.sourceFiles) members ++ [
          "modules/features/checks/_interface/bats/test-helper.bash"
        ];
        platformPredicate = _platform: true;
      };
    };
  entries = standalone ++ map mergeGroup groups;
  declaredCatalog = map (entry: entry.shard) entries;
  duplicateFixtureNames = duplicates (map (shard: shard.fixture) declaredCatalog);
  catalog = map (entry: removeAttrs entry.shard [ "fixture" ] // entry.fixture) entries;
  discoveredBatsFiles = lib.sort builtins.lessThan (
    map (path: lib.removePrefix "${toString repoRoot}/" (toString path)) (
      builtins.filter (path: lib.hasSuffix ".bats" (toString path)) (
        lib.filesystem.listFilesRecursive repoRoot
      )
    )
  );
  catalogValidation =
    if unknownGroups != [ ] then
      throw "Unknown Bats descriptor groups: ${builtins.toJSON unknownGroups}"
    else if duplicateFixtureNames != [ ] then
      throw "Bats fixture names have multiple owners: ${builtins.toJSON duplicateFixtureNames}"
    else
      (import ../../_lib/bats/validate-catalog.nix { inherit lib; }) {
        discoveredFiles = discoveredBatsFiles;
        reservedNames = [ "bats-tests" ];
        shards = declaredCatalog;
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
