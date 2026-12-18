{
  ciCheck,
  descriptors,
  lib,
  pkgs,
  repoRoot,
}:
let
  duplicates = import ../../../_lib/duplicate-names.nix { inherit lib; };
  inventoryDiff = discovered: declared: {
    missing = lib.subtractLists declared discovered;
    stale = lib.subtractLists discovered declared;
    duplicate = duplicates declared;
  };
  inventory =
    {
      discoveredManifests,
      discoveredLockfiles,
      projectList ? projects,
    }:
    let
      declaredManifests = builtins.filter (path: path != null) (
        map (project: project.manifest) projectList
      );
      declaredLockfiles = map (project: project.lock.path) projectList;
    in
    {
      manifests = inventoryDiff discoveredManifests declaredManifests;
      lockfiles = inventoryDiff discoveredLockfiles declaredLockfiles;
    };

  mkProject =
    {
      name,
      root,
      package ? pkgs.callPackage root { },
      subject ? null,
      ciTargets ? ciCheck.targets.both "rust-and-bats",
      platformPredicate ? _platform: true,
      clippyFlags ? [
        "--all-targets"
        "--all-features"
      ],
    }:
    let
      directory = lib.removePrefix "${toString repoRoot}/" (toString root);
    in
    {
      inherit name ciTargets platformPredicate;
      manifest = "${directory}/Cargo.toml";
      subjects = lib.optionalAttrs (subject != null) { ${subject} = package; };
      advisoryOnly = false;
      lock = {
        owner = name;
        path = "${directory}/Cargo.lock";
        ignoredAdvisories = [ ];
      };
      packages.default = package;
      buildVariants = [
        {
          name = "default";
          checkName = "${name}-rust";
          inherit package;
        }
      ];
      clippyVariants = [
        {
          name = "default";
          checkName = name;
          inherit package clippyFlags;
        }
      ];
    };

  projectFiles = descriptors [
    "rust-project.nix"
    "rust-projects.nix"
  ];
  loadProjects =
    path:
    let
      declaration = import ../_lib/call-descriptor.nix {
        source = path;
        kind = "Rust project";
        context = { inherit ciCheck mkProject pkgs; };
      };
      projectsForOwner = lib.toList declaration;
    in
    if
      projectsForOwner != [ ]
      && builtins.all (
        project: builtins.isAttrs project && builtins.isAttrs (project.subjects or { })
      ) projectsForOwner
    then
      projectsForOwner
    else
      throw "${toString path} must declare a Rust project, or a non-empty list of Rust projects, with an optional subjects attrset";
  projects = lib.concatMap loadProjects projectFiles;
in
{
  inherit
    duplicates
    inventory
    inventoryDiff
    projectFiles
    projects
    ;
}
