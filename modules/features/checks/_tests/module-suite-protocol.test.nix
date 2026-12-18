{ lib }:
let
  protocol = import ../_lib/eval/module-suite-protocol.nix { inherit lib; };
  fixture = import ./fixtures/module-suite-protocol.nix;
  validate = protocol.validateFixture "/repo/modules/feature/_tests/fixture.suite.nix";
in
{
  testAcceptsSelfDescribingSuite = {
    expr = validate fixture;
    expected = null;
  };

  testAcceptsSuiteWithoutFailureCases = {
    expr = validate (fixture // { failureCases = { }; });
    expected = null;
  };

  testAcceptsEvaluationCompleteSuiteWithoutFailureCases = {
    expr = validate (
      fixture
      // {
        meta = fixture.meta // {
          execution = "evaluation-complete";
          hestiaGroup = null;
        };
        failureCases = { };
      }
    );
    expected = null;
  };

  testAcceptsUniqueSuiteIdentities = {
    expr = protocol.validateSuiteIdentities [
      {
        path = "/repo/modules/feature-a/_tests/dataflow.suite.nix";
        inherit fixture;
      }
      {
        path = "/repo/modules/feature-b/_tests/dataflow.suite.nix";
        fixture = fixture // {
          meta = fixture.meta // {
            checkName = "second-module-suite-tests";
          };
        };
      }
    ];
    expected = null;
  };
}
