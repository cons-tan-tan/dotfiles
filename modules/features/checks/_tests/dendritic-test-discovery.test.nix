{ lib }:
let
  modulesRoot = ../../..;
  discovery = import ../_lib/test-discovery.nix { inherit lib; };
  isTestSource = path: lib.hasSuffix ".test.nix" (baseNameOf path);
  isFailureTest = path: lib.hasSuffix ".failure.test.nix" (baseNameOf path);
  isModuleSuite = path: lib.hasSuffix ".suite.nix" (baseNameOf path);
  isSupportPath = path: lib.hasInfix "/_tests/" (toString path);
  supportFiles = builtins.filter isSupportPath (lib.filesystem.listFilesRecursive modulesRoot);
  candidateFiles = builtins.filter isTestSource supportFiles;
  expected = {
    testFiles = builtins.filter (path: !isFailureTest path) candidateFiles;
    failureTestFiles = builtins.filter isFailureTest candidateFiles;
    moduleSuiteFiles = builtins.filter isModuleSuite supportFiles;
  };
  repositoryDiscovery = discovery.discoverRepository { inherit modulesRoot; };
  actual = discovery.classify repositoryDiscovery.files;
  sortPaths = paths: lib.sort builtins.lessThan (map toString paths);
in
{
  testDendriticPositiveTestsAreDiscovered = {
    expr = sortPaths actual.testFiles;
    expected = sortPaths expected.testFiles;
  };

  testDendriticFailureTestsAreDiscovered = {
    expr = sortPaths actual.failureTestFiles;
    expected = sortPaths expected.failureTestFiles;
  };

  testDendriticModuleSuitesAreDiscovered = {
    expr = sortPaths actual.moduleSuiteFiles;
    expected = sortPaths expected.moduleSuiteFiles;
  };

  testRepositoryDiscoveryUsesModulesSourceRoot = {
    expr = map (root: toString root.path) repositoryDiscovery.sourceRoots;
    expected = map toString [ modulesRoot ];
  };
}
