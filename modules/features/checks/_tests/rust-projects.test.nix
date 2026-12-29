{ lib, rustCatalog }:
let
  inherit (rustCatalog) projects;

  localProjects = builtins.filter (project: !project.advisoryOnly) projects;
  advisoryOnlyProjects = builtins.filter (project: project.advisoryOnly) projects;
  invalidLocalProjects = map (project: project.name) (
    builtins.filter (
      project:
      project.manifest == null
      || project.buildVariants == [ ]
      || project.clippyVariants == [ ]
      || !(builtins.isBool project.enabled)
    ) localProjects
  );
  invalidAdvisoryOnlyProjects = map (project: project.name) (
    builtins.filter (
      project: project.manifest != null || project.buildVariants != [ ] || project.clippyVariants != [ ]
    ) advisoryOnlyProjects
  );

  buildCheckNames = lib.concatMap (
    project: map (variant: variant.checkName) project.buildVariants
  ) projects;
  clippyCheckNames = lib.concatMap (
    project: map (variant: variant.checkName) project.clippyVariants
  ) projects;
  invalidAdvisories = lib.concatMap (
    project:
    map
      (advisory: {
        inherit (project) name;
        value = advisory;
      })
      (
        builtins.filter (
          advisory:
          !(builtins.isAttrs advisory)
          ||
            builtins.attrNames advisory != [
              "expiresAt"
              "id"
              "reviewedAt"
            ]
          || !(builtins.isString advisory.id)
          || advisory.id == ""
          || !(builtins.isString advisory.reviewedAt)
          || advisory.reviewedAt == ""
          || !(builtins.isInt advisory.expiresAt)
        ) project.lock.ignoredAdvisories
      )
  ) projects;
in
{
  testProjectInventory = {
    expr = rustCatalog.inventory;
    expected = {
      manifests = {
        missing = [ ];
        stale = [ ];
        duplicate = [ ];
      };
      lockfiles = {
        missing = [ ];
        stale = [ ];
        duplicate = [ ];
      };
    };
  };

  testInventoryDiagnostics = {
    expr = {
      missing = rustCatalog.inventoryDiff [ "registered/Cargo.toml" ] [ ];
      stale = rustCatalog.inventoryDiff [ ] [ "stale/Cargo.toml" ];
      duplicate =
        rustCatalog.inventoryDiff
          [ "duplicate/Cargo.toml" ]
          [
            "duplicate/Cargo.toml"
            "duplicate/Cargo.toml"
          ];
    };
    expected = {
      missing = {
        missing = [ "registered/Cargo.toml" ];
        stale = [ ];
        duplicate = [ ];
      };
      stale = {
        missing = [ ];
        stale = [ "stale/Cargo.toml" ];
        duplicate = [ ];
      };
      duplicate = {
        missing = [ ];
        stale = [ ];
        duplicate = [ "duplicate/Cargo.toml" ];
      };
    };
  };

  testProjectNamesAreUnique = {
    expr = rustCatalog.duplicates (map (project: project.name) projects);
    expected = [ ];
  };

  testLocalProjectsDeclareChecks = {
    expr = invalidLocalProjects;
    expected = [ ];
  };

  testAdvisoryOnlyProjectsDeclareNoChecks = {
    expr = invalidAdvisoryOnlyProjects;
    expected = [ ];
  };

  testBuildCheckNamesAreUnique = {
    expr = rustCatalog.duplicates buildCheckNames;
    expected = [ ];
  };

  testClippyCheckNamesAreUnique = {
    expr = rustCatalog.duplicates clippyCheckNames;
    expected = [ ];
  };

  testIgnoredAdvisoryShape = {
    expr = invalidAdvisories;
    expected = [ ];
  };
}
