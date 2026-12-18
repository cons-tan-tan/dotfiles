{
  ciCheck,
  harness,
  pkgs,
  testDiscovery,
}:
let
  bootstrap = import ../_data/bootstrap-paths.nix;
  positiveValues = harness.positiveValues bootstrap.all;
  discoveryCheckName = testDiscovery.checkName bootstrap.discovery;
  diagnosticContract = harness.isolatedFailureCheck {
    name = "test-discovery-diagnostics";
    path = ../_tests/fixtures/test-discovery-diagnostics.failure.fixture.nix;
  };
  buildEntries.${discoveryCheckName} = ciCheck.buildEntry (ciCheck.targets.both "eval-tests") (
    pkgs.linkFarm discoveryCheckName [
      {
        name = "positive";
        path = positiveValues.${discoveryCheckName};
      }
      {
        name = "diagnostics";
        path = diagnosticContract;
      }
    ]
  );
  evaluationCompleteChecks = removeAttrs positiveValues [ discoveryCheckName ];
in
{
  inherit buildEntries evaluationCompleteChecks;
}
