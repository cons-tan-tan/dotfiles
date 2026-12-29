{ lib, pkgs }:
let
  package = pkgs.callPackage ../_packages/companion-deploy { };
  findCollisions =
    resources:
    let
      claim = owner: kind: destination: { inherit owner kind destination; };
      claims = lib.concatLists (
        lib.mapAttrsToList (
          owner: resource:
          map (file: claim owner "file" file.destination) (resource.files or [ ])
          ++ map (tree: claim owner "tree" tree.destination) (resource.trees or [ ])
          ++ map (claim owner "directory") (resource.directories or [ ])
        ) resources
      );
      # Tree sync keeps the root directory but can delete any descendant.
      blocks =
        parent: child:
        if parent.destination == child.destination then
          parent.kind == "file" || (parent.kind == "tree" && child.kind != "directory")
        else
          parent.kind != "directory" && lib.hasPrefix "${parent.destination}/" child.destination;
    in
    lib.concatLists (
      lib.imap0 (
        index: left:
        map (right: { inherit left right; }) (
          builtins.filter (right: blocks left right || blocks right left) (lib.drop (index + 1) claims)
        )
      ) claims
    );
  mkActivations =
    {
      root,
      deployments,
      staticResources,
    }:
    let
      owned = prefix: lib.mapAttrs' (owner: resource: lib.nameValuePair "${prefix}/${owner}" resource);
      collisions = findCollisions (owned "deployments" deployments // owned "static" staticResources);
      activation =
        name: after: resources:
        let
          values = builtins.attrValues resources;
          manifest = pkgs.writeText "windows-${name}-deploy.json" (
            builtins.toJSON {
              inherit root;
              directories = lib.concatMap (resource: resource.directories) values;
              files = lib.concatMap (resource: resource.files) values;
              trees = lib.concatMap (resource: resource.trees) values;
            }
          );
        in
        lib.hm.dag.entryAfter [ after ] ''
          run ${lib.getExe package} ${lib.escapeShellArg manifest}
        '';
    in
    if collisions != [ ] then
      throw "Windows companion resource destinations have multiple owners: ${builtins.toJSON collisions}"
    else
      lib.optionalAttrs (deployments != { }) {
        deployWindowsCompanion = activation "files" "writeBoundary" deployments;
      }
      // lib.optionalAttrs (staticResources != { }) {
        deployWindowsCompanionStatic = activation "static" "linkGeneration" staticResources;
      };
in
{
  inherit mkActivations package;
}
