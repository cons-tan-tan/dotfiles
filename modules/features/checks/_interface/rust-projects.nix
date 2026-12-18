{
  ciCheck,
  files,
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
  relativePath = path: lib.removePrefix "${toString repoRoot}/" (toString path);
  cargoFiles =
    name: map relativePath (builtins.filter (path: baseNameOf path == name) files.moduleFiles);
  inventory = {
    manifests = inventoryDiff (cargoFiles "Cargo.toml") (
      builtins.filter (path: path != null) (map (project: project.manifest) projects)
    );
    lockfiles = inventoryDiff (cargoFiles "Cargo.lock") (map (project: project.lock.path) projects);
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
      directory = relativePath root;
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

  projectFiles = files.descriptors [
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
