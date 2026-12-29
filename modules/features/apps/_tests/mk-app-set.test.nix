{ lib, pkgs }:
let
  appSet = import ../_interface/app-set.nix { inherit lib; };
  fixtureScript = pkgs.writeShellApplication {
    name = "fixture-app";
    text = "true";
  };
  customValidation = pkgs.writeText "custom-app-validation" "validated";
  customApp = {
    type = "app";
    meta.description = "Custom fixture application";
    program = "/bin/true";
  };
  fixture = appSet.mkAppSet {
    entries = {
      custom = {
        app = customApp;
        validation = customValidation;
      };
      fixture = {
        description = "Fixture application";
        script = fixtureScript;
      };
    };
  };
  expectedNames = [
    "custom"
    "fixture"
  ];
in
{
  testAppsAndValidationsHaveExactNames = {
    expr = {
      apps = builtins.attrNames fixture.apps;
      validationsByName = builtins.attrNames fixture.validationsByName;
    };
    expected = {
      apps = expectedNames;
      validationsByName = expectedNames;
    };
  };

  testListingAppsLeavesDerivationContentsLazy =
    let
      mixed = appSet.mkAppSet {
        entries = {
          custom = {
            app = customApp;
            validation = throw "forced an unrelated custom validation";
          };
          good = {
            description = "Working fixture";
            script = fixtureScript;
          };
          lazy = {
            description = "Lazy fixture";
            script = {
              type = "derivation";
              outPath = throw "listing apps forced a script path";
            };
          };
          shell = {
            description = "Unrelated fixture";
            script = throw "forced an unrelated shell script";
          };
        };
      };
    in
    {
      expr = {
        names = builtins.attrNames mixed.apps;
        program = mixed.apps.good.program;
        validation = mixed.validationsByName.good.drvPath;
      };
      expected = {
        names = [
          "custom"
          "good"
          "lazy"
          "shell"
        ];
        program = lib.getExe fixtureScript;
        validation = fixtureScript.drvPath;
      };
    };

  testShellAppDerivesProgramAndDefaultValidation = {
    expr = {
      inherit (fixture.apps.fixture) type;
      inherit (fixture.apps.fixture.meta) description;
      program = lib.hasSuffix "/bin/fixture-app" fixture.apps.fixture.program;
      validation = fixture.validationsByName.fixture.drvPath;
    };
    expected = {
      type = "app";
      description = "Fixture application";
      program = true;
      validation = fixtureScript.drvPath;
    };
  };

  testCustomAppAndValidationRemainPaired = {
    expr = {
      app = fixture.apps.custom;
      validation = fixture.validationsByName.custom.drvPath;
    };
    expected = {
      app = customApp;
      validation = customValidation.drvPath;
    };
  };
}
