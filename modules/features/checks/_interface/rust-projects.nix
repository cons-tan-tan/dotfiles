{
  ciCheck,
  descriptors,
  lib,
  pkgs,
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

  projectFiles = descriptors [
    "rust-project.nix"
    "rust-projects.nix"
  ];
  loadProjects =
    path:
    let
      declaration = import path { inherit ciCheck pkgs; };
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
