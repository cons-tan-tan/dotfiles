{ lib, pkgs }:
let
  package = pkgs.callPackage ../_packages/companion-deploy { };
  findCollisions =
    resources:
    let
      claim = owner: kind: item: {
        inherit (item) destination;
        inherit owner kind;
      };
      claims = lib.concatLists (
        lib.mapAttrsToList (
          owner: resource:
          map (claim owner "file") (resource.files or [ ]) ++ map (claim owner "tree") (resource.trees or [ ])
        ) resources
      );
      overlaps =
        left: right: left == right || lib.hasPrefix "${left}/" right || lib.hasPrefix "${right}/" left;
    in
    lib.concatLists (
      lib.imap0 (
        index: left:
        map (right: { inherit left right; }) (
          builtins.filter (right: overlaps left.destination right.destination) (lib.drop (index + 1) claims)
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
