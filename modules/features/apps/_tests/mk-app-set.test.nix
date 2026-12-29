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
      brokenCustom = {
        app = customApp;
        validation = throw "forced an unrelated custom validation";
      };
      brokenShell = {
        description = "Unrelated fixture";
        script = throw "forced an unrelated shell script";
      };
      custom = {
        app = customApp;
        validation = customValidation;
      };
      fixture = {
        description = "Fixture application";
        script = fixtureScript;
      };
      lazy = {
        description = "Lazy fixture";
        script = {
          type = "derivation";
          outPath = throw "listing apps forced a script path";
        };
      };
    };
  };
  expectedNames = [
    "brokenCustom"
    "brokenShell"
    "custom"
    "fixture"
    "lazy"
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

  testShellAppDerivesProgramAndDefaultValidation = {
    expr = {
      inherit (fixture.apps.fixture) type;
      inherit (fixture.apps.fixture.meta) description;
      program = fixture.apps.fixture.program;
      validation = fixture.validationsByName.fixture.drvPath;
    };
    expected = {
      type = "app";
      description = "Fixture application";
      program = "${fixtureScript}/bin/fixture-app";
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
