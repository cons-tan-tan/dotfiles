{ lib, pkgs }:
let
  package = pkgs.callPackage ../_packages/companion-deploy { };
  validateResources =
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
      collisions = lib.concatLists (
        lib.imap0 (
          index: left:
          map (right: { inherit left right; }) (
            builtins.filter (right: overlaps left.destination right.destination) (lib.drop (index + 1) claims)
          )
        ) claims
      );
    in
    if collisions != [ ] then
      throw "Windows companion resource destinations have multiple owners: ${builtins.toJSON collisions}"
    else
      resources;
  mkActivation =
    {
      after,
      name,
      root,
      resources,
    }:
    let
      validatedResources = validateResources resources;
      resourceValues = builtins.attrValues validatedResources;
      manifest = pkgs.writeText "windows-${name}-deploy.json" (
        builtins.toJSON {
          inherit root;
          directories = lib.concatMap (resource: resource.directories) resourceValues;
          files = lib.concatMap (resource: resource.files) resourceValues;
          trees = lib.concatMap (resource: resource.trees) resourceValues;
        }
      );
    in
    lib.hm.dag.entryAfter after ''
      run ${lib.getExe package} ${lib.escapeShellArg manifest}
    '';
in
{
  inherit mkActivation package validateResources;
}
