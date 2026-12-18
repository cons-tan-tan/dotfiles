{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  lib = import (nixpkgsPath + "/lib");
  harness = import (repoRoot + "/modules/features/checks/_lib/eval/module-suite-harness.nix") {
    ciCheck = { };
    inputs = { };
    inherit lib repoRoot;
    pkgs = { };
  };
  path = "/repo/modules/feature/_tests/fixture.suite.nix";
  fixture = {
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
  };
  validateFailure =
    changes:
    harness.validateFixture path (
      fixture // { failureCases.exampleFailure = fixture.failureCases.exampleFailure // changes; }
    );
  force = value: builtins.deepSeq value true;
  cases = {
    unknownRootField = {
      expression = harness.validateFixture path (fixture // { unexpected = true; });
      expectedFragment = "must contain exactly failureCases, meta, and tests";
    };
    invalidMetadata = {
      expression = harness.validateFixture path (
        fixture // { meta = removeAttrs fixture.meta [ "execution" ]; }
      );
      expectedFragment = "has invalid Module suite metadata";
    };
    invalidCheckName = {
      expression = harness.validateFixture path (
        fixture
        // {
          meta = fixture.meta // {
            checkName = "invalid_check_name";
          };
        }
      );
      expectedFragment = "has invalid Module suite metadata";
    };
    emptyPositiveTests = {
      expression = harness.validateFixture path (fixture // { tests = { }; });
      expectedFragment = "must define at least one positive test";
    };
    malformedPositiveTest = {
      expression = harness.validateFixture path (
        fixture
        // {
          tests.testExample = {
            expr = true;
          };
        }
      );
      expectedFragment = "contains invalid positive tests";
    };
    unknownPositiveTestField = {
      expression = harness.validateFixture path (
        fixture
        // {
          tests.testExample = fixture.tests.testExample // {
            unexpected = true;
          };
        }
      );
      expectedFragment = "contains invalid positive tests";
    };
    missingFailureExpression = {
      expression = harness.validateFixture path (
        fixture
        // {
          failureCases.exampleFailure = removeAttrs fixture.failureCases.exampleFailure [ "expression" ];
        }
      );
      expectedFragment = "contains invalid failure cases";
    };
    emptyExpectedFragments = {
      expression = validateFailure { expectedFragments = [ ]; };
      expectedFragment = "contains invalid failure cases";
    };
    blankExpectedFragment = {
      expression = validateFailure { expectedFragments = [ "  " ]; };
      expectedFragment = "contains invalid failure cases";
    };
    unknownFailureCaseField = {
      expression = validateFailure { unexpected = true; };
      expectedFragment = "contains invalid failure cases";
    };
    evaluationCompleteFailureCase = {
      expression = harness.validateFixture path (
        fixture
        // {
          meta = fixture.meta // {
            execution = "evaluation-complete";
            hestiaGroup = null;
          };
        }
      );
      expectedFragment = "evaluation-complete suites cannot define failure cases";
    };
    duplicateSuitePath = {
      expression = force (
        harness.validateSuiteIdentities [
          {
            inherit fixture path;
          }
          {
            inherit fixture path;
          }
        ]
      );
      expectedFragment = "Module suite paths must be unique";
    };
    duplicateSuiteCheckName = {
      expression = force (
        harness.validateSuiteIdentities [
          {
            inherit fixture;
            path = "/repo/modules/feature-a/_tests/fixture.suite.nix";
          }
          {
            inherit fixture;
            path = "/repo/modules/feature-b/_tests/fixture.suite.nix";
          }
        ]
      );
      expectedFragment = "Module suite check names must be unique";
    };
  };
in
if caseName == null then cases else cases.${caseName}.expression
