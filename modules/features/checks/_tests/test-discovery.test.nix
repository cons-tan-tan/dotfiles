{ lib, repositoryFiles }:
let
  ciCheck = import ../../ci/_interface/check.nix { inherit lib; };
  discovery = import ../_lib/test-discovery.nix { inherit lib; };
  bootstrap = import ../_data/bootstrap-paths.nix;
  inventory = import ../_interface/eval/inventory.nix {
    inherit (repositoryFiles) moduleTests;
    testDiscovery = discovery;
  };
  validateBatsCatalog = import ../_lib/bats/validate-catalog.nix { inherit lib; };
  checkTargets = ciCheck.targets.linux "eval-tests";
  producer =
    owner: name: value:
    ciCheck.mkBuildProducer {
      inherit owner;
      entries.${name} = ciCheck.buildEntry checkTargets value;
    };
  classified = discovery.classify [
    "/repo/modules/feature-a/_tests/alpha.test.nix"
    "/repo/modules/feature-b/_tests/beta.test.nix"
    "/repo/modules/feature-b/_tests/gamma.failure.test.nix"
    "/repo/modules/feature-c/_tests/delta.suite.nix"
    "/repo/modules/feature-b/module.nix"
  ];
in
{
  testClassifiesTestsAcrossFeatureOwners = {
    expr = {
      tests = map discovery.checkName classified.testFiles;
      failures = map discovery.failureCheckName classified.failureTestFiles;
      suites = map toString classified.moduleSuiteFiles;
    };
    expected = {
      tests = [
        "alpha-tests"
        "beta-tests"
      ];
      failures = [ "gamma-failure-tests" ];
      suites = [ "/repo/modules/feature-c/_tests/delta.suite.nix" ];
    };
  };

  testDiscoveryKeepsDistinctSourceBoundaries =
    let
      files = discovery.selectRepositoryFiles "/repo" [
        "/repo/modules/features/z/_tests/manual-check.nix"
        "/repo/modules/features/a/_tests/manual-check.nix"
        "/repo/modules/features/a/manual-check.nix"
        "/repo/modules/features-extra/_tests/manual-check.nix"
        "/repo/modules/flake/_tests/alpha.test.nix"
        "/repo/modules-extra/_tests/beta.test.nix"
        "/repo/modules/features/b/_tests/test.bats"
        "/repo/unassigned.bats"
      ];
    in
    {
      expr = {
        inherit (files) moduleTests batsFiles;
        descriptors = files.descriptors [ "manual-check.nix" ];
      };
      expected = {
        moduleTests = [
          "/repo/modules/features/z/_tests/manual-check.nix"
          "/repo/modules/features/a/_tests/manual-check.nix"
          "/repo/modules/features-extra/_tests/manual-check.nix"
          "/repo/modules/flake/_tests/alpha.test.nix"
          "/repo/modules/features/b/_tests/test.bats"
        ];
        descriptors = [
          "/repo/modules/features/a/_tests/manual-check.nix"
          "/repo/modules/features/z/_tests/manual-check.nix"
        ];
        batsFiles = [
          "modules/features/b/_tests/test.bats"
          "unassigned.bats"
        ];
      };
    };

  testFailureTestsAreNotAlsoPositiveTests = {
    expr = {
      positive = classified.testFiles;
      failure = classified.failureTestFiles;
    };
    expected = {
      positive = [
        "/repo/modules/feature-a/_tests/alpha.test.nix"
        "/repo/modules/feature-b/_tests/beta.test.nix"
      ];
      failure = [ "/repo/modules/feature-b/_tests/gamma.failure.test.nix" ];
    };
  };

  testEvaluationInventoryContainsOnlyAutoPositiveSuites = {
    expr = {
      autoPositive = builtins.elem "ci-check-tests" (map discovery.checkName inventory.testFiles);
      bootstrapPositive = builtins.any (
        path: builtins.elem path inventory.testFiles
      ) bootstrap.evaluationComplete;
      failureSuite = builtins.elem "home-contract-protocol.failure.test.nix" (
        map baseNameOf inventory.testFiles
      );
      moduleSuite = builtins.elem "unfree-policy.suite.nix" (map baseNameOf inventory.testFiles);
      sourcesExist = builtins.all builtins.pathExists bootstrap.all;
    };
    expected = {
      autoPositive = true;
      bootstrapPositive = false;
      failureSuite = false;
      moduleSuite = false;
      sourcesExist = true;
    };
  };

  testBootstrapExclusionUsesCanonicalPath = {
    expr =
      discovery.excludePaths
        [ "/repo/modules/checks/_tests/shared.test.nix" ]
        [
          "/repo/modules/checks/_tests/shared.test.nix"
          "/repo/modules/feature/_tests/shared.test.nix"
        ];
    expected = [ "/repo/modules/feature/_tests/shared.test.nix" ];
  };

  testRejectsDuplicateBasenamesAcrossFeatureOwners = {
    expr = discovery.duplicateNames [
      (discovery.checkName "/repo/modules/checks/_tests/shared.test.nix")
      (discovery.checkName "/repo/modules/feature/_tests/shared.test.nix")
    ];
    expected = [ "shared-tests" ];
  };

  testDuplicatesPreserveFirstAppearanceAndContext =
    let
      path = builtins.toFile "check-name" "";
      names = discovery.duplicateNames [
        "z"
        path
        "other"
        path
        "z"
        path
      ];
    in
    {
      expr = {
        inherit names;
        hasContext = builtins.hasContext (builtins.elemAt names 1);
      };
      expected = {
        names = [
          "z"
          path
        ];
        hasContext = true;
      };
    };

  testUniqueCheckOwnersCompose = {
    expr =
      let
        composition = ciCheck.composeBuildProducers {
          producers = [
            (producer "alpha" "alpha" { marker = 1; })
            (producer "beta" "beta" { marker = 2; })
          ];
        };
      in
      {
        checkNames = builtins.attrNames composition.checks;
        markers = lib.mapAttrs (_: check: check.marker) composition.checks;
        inherit (composition) routes;
      };
    expected = {
      checkNames = [
        "alpha"
        "beta"
      ];
      markers = {
        alpha = 1;
        beta = 2;
      };
      routes = {
        alpha = checkTargets;
        beta = checkTargets;
      };
    };
  };

  testBuildRouteCompositionDoesNotForceCheckValues = {
    expr =
      (ciCheck.composeBuildProducers {
        producers = [
          (producer "lazy" "lazy" (throw "build check value was forced"))
        ];
      }).routes;
    expected.lazy = checkTargets;
  };

  testManualRoutesDoNotForceArtifactPaths = {
    expr =
      (ciCheck.composeBuildProducers {
        producers = import ../_interface/manual.nix {
          inherit ciCheck lib;
          descriptors = _: [ ./fixtures/deferred-artifact.nix ];
          currentTargets = { };
          flake = { };
          inputs = { };
          pkgs.stdenv.hostPlatform.isLinux = true;
          repoRoot = ../../../..;
          username = "test";
        };
      }).routes.package-smoke-tests;
    expected = ciCheck.targets.both "package-smoke";
  };

  testBatsCatalogAcceptsExactAssignment = {
    expr = validateBatsCatalog {
      discoveredFiles = [ "bats/a.bats" ];
      shards = [
        {
          name = "fixture";
          testFiles = [ "bats/a.bats" ];
        }
      ];
    };
    expected = true;
  };

}
