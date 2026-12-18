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
  buildEntries.${discoveryCheckName} = ciCheck.buildEntry (ciCheck.targets.both "eval-tests") (
    pkgs.linkFarm discoveryCheckName {
      positive = positiveValues.${discoveryCheckName};
      diagnostics = harness.isolatedFailureCheck {
        name = "test-discovery-diagnostics";
        path = ../_tests/fixtures/test-discovery-diagnostics.failure.fixture.nix;
      };
    }
  );
  evaluationCompleteChecks = removeAttrs positiveValues [ discoveryCheckName ];
in
{
  inherit buildEntries evaluationCompleteChecks;
}
