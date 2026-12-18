{
  moduleTests,
  testDiscovery,
}:
let
  bootstrap = import ../../_data/bootstrap-paths.nix;
  classifiedTests = testDiscovery.classify moduleTests;
in
{
  inherit (classifiedTests) moduleSuiteFiles failureTestFiles;
  testFiles = testDiscovery.excludePaths bootstrap.all classifiedTests.testFiles;
}
