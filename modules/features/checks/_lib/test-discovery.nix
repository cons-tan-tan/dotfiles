{ lib }:
let
  testSuffix = ".test.nix";
  failureTestSuffix = ".failure.test.nix";
  moduleSuiteSuffix = ".suite.nix";

  duplicateNames = import ../../../_lib/duplicate-names.nix { inherit lib; };
  testStem = path: lib.removeSuffix testSuffix (baseNameOf path);
  failureStem = path: lib.removeSuffix failureTestSuffix (baseNameOf path);
  selectRepositoryFiles =
    repoRoot: files:
    let
      under =
        directory:
        builtins.filter (path: lib.hasPrefix "${toString repoRoot}/${directory}/" (toString path));
      relative = path: lib.removePrefix "${toString repoRoot}/" (toString path);
      moduleFiles = under "modules" files;
      moduleTests = builtins.filter (path: lib.hasInfix "/_tests/" (relative path)) moduleFiles;
      featureTests = under "modules/features" moduleTests;
      orderedTests = lib.sort builtins.lessThan featureTests;
    in
    {
      inherit moduleFiles moduleTests;
      contracts =
        kind:
        let
          suffix = ".${lib.toLower kind}-contract.nix";
          contracts = map (source: {
            inherit source;
            name = lib.removeSuffix suffix (baseNameOf source);
          }) (builtins.filter (path: lib.hasSuffix suffix (baseNameOf path)) featureTests);
          duplicates = duplicateNames (map (entry: entry.name) contracts);
        in
        if contracts == [ ] then
          throw "No Feature-owned ${kind} contracts were discovered"
        else if duplicates != [ ] then
          throw "Duplicate Feature-owned ${kind} contract names: ${builtins.toJSON duplicates}"
        else
          contracts;
      descriptors = names: builtins.filter (path: builtins.elem (baseNameOf path) names) orderedTests;
      # Include misplaced Bats tests so catalog validation can report them.
      batsFiles = lib.sort builtins.lessThan (
        map relative (builtins.filter (path: lib.hasSuffix ".bats" (baseNameOf path)) files)
      );
    };
in
{
  inherit duplicateNames failureStem selectRepositoryFiles;

  discoverRepository =
    repoRoot: selectRepositoryFiles repoRoot (lib.filesystem.listFilesRecursive repoRoot);

  excludePaths =
    excludedPaths: files:
    let
      excluded = map toString excludedPaths;
    in
    builtins.filter (path: !builtins.elem (toString path) excluded) files;

  classify =
    files:
    let
      failureTestFiles = builtins.filter (path: lib.hasSuffix failureTestSuffix (baseNameOf path)) files;
      moduleSuiteFiles = builtins.filter (path: lib.hasSuffix moduleSuiteSuffix (baseNameOf path)) files;
      testFiles = builtins.filter (
        path:
        lib.hasSuffix testSuffix (baseNameOf path) && !lib.hasSuffix failureTestSuffix (baseNameOf path)
      ) files;
    in
    {
      inherit moduleSuiteFiles failureTestFiles testFiles;
    };

  checkName = path: "${testStem path}-tests";
  failureCheckName = path: "${failureStem path}-failure-tests";

  collidingNames = left: right: lib.intersectLists (lib.unique left) (lib.unique right);
}
