{
  meta = {
    checkName = "fixture-module-suite-tests";
    execution = "build";
    hestiaGroup = "eval-tests";
  };
  tests.testExample = {
    expr = 1;
    expected = 1;
  };
  failureCases.exampleFailure = {
    expression = throw "fixture failure";
    expectedFragments = [ "fixture failure" ];
  };
}
