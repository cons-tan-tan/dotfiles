{
  ciCheck,
  lib,
  pkgs,
  repoRoot,
  repositoryFiles,
}:
let
  catalog = import ../_interface/rust-projects.nix {
    inherit
      ciCheck
      lib
      pkgs
      repoRoot
      ;
    files = repositoryFiles;
  };
  inherit (catalog) projects;

  localProjects = builtins.filter (project: !project.advisoryOnly) projects;
  advisoryOnlyProjects = builtins.filter (project: project.advisoryOnly) projects;
  invalidLocalProjects = map (project: project.name) (
    builtins.filter (
      project:
      project.manifest == null
      || project.buildVariants == [ ]
      || project.clippyVariants == [ ]
      || !(builtins.isFunction project.platformPredicate)
    ) localProjects
  );
  invalidAdvisoryOnlyProjects = map (project: project.name) (
    builtins.filter (
      project:
      project.manifest != null
      || project.buildVariants != [ ]
      || project.clippyVariants != [ ]
      || project.packages != { }
    ) advisoryOnlyProjects
  );

  buildCheckNames = lib.concatMap (
    project: map (variant: variant.checkName) project.buildVariants
  ) projects;
  clippyCheckNames = lib.concatMap (
    project: map (variant: variant.checkName) project.clippyVariants
  ) projects;
  subjectNames = lib.concatMap (project: builtins.attrNames (project.subjects or { })) projects;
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
            lib.sort lib.lessThan (builtins.attrNames advisory) != [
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
    expr = catalog.inventory;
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
      missing = catalog.inventoryDiff [ "registered/Cargo.toml" ] [ ];
      stale = catalog.inventoryDiff [ ] [ "stale/Cargo.toml" ];
      duplicate =
        catalog.inventoryDiff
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
    expr = catalog.duplicates (map (project: project.name) projects);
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
    expr = catalog.duplicates buildCheckNames;
    expected = [ ];
  };

  testClippyCheckNamesAreUnique = {
    expr = catalog.duplicates clippyCheckNames;
    expected = [ ];
  };

  testRustSubjectNamesAreUnique = {
    expr = catalog.duplicates subjectNames;
    expected = [ ];
  };

  testIgnoredAdvisoryShape = {
    expr = invalidAdvisories;
    expected = [ ];
  };
}
