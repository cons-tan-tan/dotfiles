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
  fixture = import ./fixtures/module-suite-protocol.nix;
  validateWith = fields: harness.validateFixture path (fixture // fields);
  validateFailure =
    changes:
    validateWith {
      failureCases.exampleFailure = fixture.failureCases.exampleFailure // changes;
    };
  cases = {
    unknownRootField = {
      expression = validateWith { unexpected = true; };
      expectedFragment = "must contain exactly failureCases, meta, and tests";
    };
    invalidMetadata = {
      expression = validateWith { meta = removeAttrs fixture.meta [ "execution" ]; };
      expectedFragment = "has invalid Module suite metadata";
    };
    invalidCheckName = {
      expression = validateWith {
        meta = fixture.meta // {
          checkName = "invalid_check_name";
        };
      };
      expectedFragment = "has invalid Module suite metadata";
    };
    emptyPositiveTests = {
      expression = validateWith { tests = { }; };
      expectedFragment = "must define at least one positive test";
    };
    malformedPositiveTest = {
      expression = validateWith { tests.testExample.expr = true; };
      expectedFragment = "contains invalid positive tests";
    };
    unknownPositiveTestField = {
      expression = validateWith {
        tests.testExample = fixture.tests.testExample // {
          unexpected = true;
        };
      };
      expectedFragment = "contains invalid positive tests";
    };
    missingFailureExpression = {
      expression = validateWith {
        failureCases.exampleFailure = removeAttrs fixture.failureCases.exampleFailure [ "expression" ];
      };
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
      expression = validateWith {
        meta = fixture.meta // {
          execution = "evaluation-complete";
          hestiaGroup = null;
        };
      };
      expectedFragment = "evaluation-complete suites cannot define failure cases";
    };
    duplicateSuitePath = {
      expression = harness.validateSuiteIdentities [
        {
          inherit fixture path;
        }
        {
          inherit fixture path;
        }
      ];
      expectedFragment = "Module suite paths must be unique";
    };
    duplicateSuiteCheckName = {
      expression = harness.validateSuiteIdentities [
        {
          inherit fixture;
          path = "/repo/modules/feature-a/_tests/fixture.suite.nix";
        }
        {
          inherit fixture;
          path = "/repo/modules/feature-b/_tests/fixture.suite.nix";
        }
      ];
      expectedFragment = "Module suite check names must be unique";
    };
  };
in
if caseName == null then cases else cases.${caseName}.expression
