{
  lib,
  repoRoot,
  repositoryFiles,
}:
let
  modulesRoot = repoRoot + "/modules";
  discovery = import ../_lib/test-discovery.nix { inherit lib; };
  isTestSource = path: lib.hasSuffix ".test.nix" (baseNameOf path);
  isFailureTest = path: lib.hasSuffix ".failure.test.nix" (baseNameOf path);
  isModuleSuite = path: lib.hasSuffix ".suite.nix" (baseNameOf path);
  isSupportPath = path: lib.hasInfix "/_tests/" (toString path);
  moduleFiles = lib.filesystem.listFilesRecursive modulesRoot;
  supportFiles = builtins.filter isSupportPath moduleFiles;
  candidateFiles = builtins.filter isTestSource supportFiles;
  expected = {
    testFiles = builtins.filter (path: !isFailureTest path) candidateFiles;
    failureTestFiles = builtins.filter isFailureTest candidateFiles;
    moduleSuiteFiles = builtins.filter isModuleSuite supportFiles;
  };
  actual = discovery.classify repositoryFiles.moduleTests;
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
    expr = sortPaths repositoryFiles.moduleFiles;
    expected = sortPaths moduleFiles;
  };
}
