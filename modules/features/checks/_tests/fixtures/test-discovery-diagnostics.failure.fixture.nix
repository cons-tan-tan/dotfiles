{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  lib = import (nixpkgsPath + "/lib");
  ciCheck = import (repoRoot + "/modules/features/ci/_interface/check.nix") { inherit lib; };
  checksLib = repoRoot + "/modules/features/checks/_lib";
  testDiscovery = import (checksLib + "/test-discovery.nix") { inherit lib; };
  validateBatsCatalog = import (checksLib + "/bats/validate-catalog.nix") { inherit lib; };
  harness = import (checksLib + "/eval/harness.nix") {
    inherit
      ciCheck
      lib
      repoRoot
      testDiscovery
      ;
    # These cases fail during name/metadata validation before a derivation is made.
    pkgs = { };
    testContext = { };
  };
  checkTargets = ciCheck.targets.linux "eval-tests";
  producer =
    owner: names:
    ciCheck.mkBuildProducer {
      inherit owner;
      entries = lib.genAttrs names (_: ciCheck.buildEntry checkTargets { });
    };
  force = value: builtins.deepSeq value true;
  cases = {
    duplicatePositiveEvalChecks = {
      expression = force (
        harness.positiveValues [
          "/fixture/first/shared.test.nix"
          "/fixture/second/shared.test.nix"
        ]
      );
      expectedFragment = ''positive eval suites produces duplicate check names: ["shared-tests"]'';
    };

    duplicateFailureEvalChecks = {
      expression = force (
        harness.failureEntries [
          "/fixture/first/shared.failure.test.nix"
          "/fixture/second/shared.failure.test.nix"
        ]
      );
      expectedFragment = ''failure eval suites produces duplicate check names: ["shared-failure-tests"]'';
    };

    checkOwnerCollision = {
      expression = force (
        ciCheck.composeBuildProducers {
          producers = [
            (producer "alpha" [
              "package-smoke-tests"
              "reuse-lint"
            ])
            (producer "beta" [
              "reuse-lint"
              "safe-fetch-e2e"
            ])
          ];
        }
      );
      expectedFragment = ''check owner collisions: [{"name":"reuse-lint","owners":["alpha","beta"]}]'';
    };

    reservedCheckCollision = {
      expression = force (
        ciCheck.composeBuildProducers {
          producers = [
            (producer "alpha" [ "shared" ])
          ];
          reservedCheckNames = [ "shared" ];
        }
      );
      expectedFragment = ''"owners":["alpha","reserved"]'';
    };

    missingHestiaMetadata = {
      expression = force (
        ciCheck.composeBuildProducers {
          producers = [
            {
              owner = "alpha";
              checks.unannotated = {
                marker = 1;
              };
              routes = { };
            }
          ];
        }
      );
      expectedFragment = "invalid CI build check producers: [0]";
    };

    unknownExecutionClassification = {
      expression = force (
        ciCheck.mkBuildProducer {
          owner = "alpha";
          entries.unknown = ciCheck.buildEntry (ciCheck.targets.both "unknown-group") { };
        }
      );
      expectedFragment = "CI check targets contain invalid groups for systems";
    };

    selectedManualArtifactMustBeADerivation = {
      expression =
        force
          (import ./manual-composition.nix {
            inherit ciCheck lib repoRoot;
            artifact = "not a derivation";
          }).checks.package-smoke-tests;
      expectedFragment = "Manual check descriptors contain invalid artifacts";
    };

    duplicateBatsFile = {
      expression = force (validateBatsCatalog {
        discoveredFiles = [ "bats/a.bats" ];
        shards = [
          {
            name = "first";
            testFiles = [ "bats/a.bats" ];
          }
          {
            name = "second";
            testFiles = [ "bats/a.bats" ];
          }
        ];
      });
      expectedFragment = ''Bats files assigned to multiple shards: ["bats/a.bats"]'';
    };

    duplicateBatsShardName = {
      expression = force (validateBatsCatalog {
        discoveredFiles = [
          "bats/a.bats"
          "bats/b.bats"
        ];
        shards = [
          {
            name = "fixture";
            testFiles = [ "bats/a.bats" ];
          }
          {
            name = "fixture";
            testFiles = [ "bats/b.bats" ];
          }
        ];
      });
      expectedFragment = ''duplicate Bats shard names: ["fixture"]'';
    };

    staleBatsCatalogEntry = {
      expression = force (validateBatsCatalog {
        discoveredFiles = [ "bats/a.bats" ];
        shards = [
          {
            name = "fixture";
            testFiles = [
              "bats/a.bats"
              "bats/missing.bats"
            ];
          }
        ];
      });
      expectedFragment = ''Bats shard manifest references missing files: ["bats/missing.bats"]'';
    };

    unassignedBatsFile = {
      expression = force (validateBatsCatalog {
        discoveredFiles = [
          "bats/a.bats"
          "bats/b.bats"
        ];
        shards = [
          {
            name = "fixture";
            testFiles = [ "bats/a.bats" ];
          }
        ];
      });
      expectedFragment = ''Bats files are not assigned to a shard: ["bats/b.bats"]'';
    };

    reservedBatsShardName = {
      expression = force (validateBatsCatalog {
        discoveredFiles = [ "bats/a.bats" ];
        reservedNames = [ "bats-tests" ];
        shards = [
          {
            name = "bats-tests";
            testFiles = [ "bats/a.bats" ];
          }
        ];
      });
      expectedFragment = ''Bats shard names collide with reserved check names: ["bats-tests"]'';
    };
  };
in
if caseName == null then cases else cases.${caseName}.expression
