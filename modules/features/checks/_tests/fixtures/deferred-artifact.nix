{ pkgs }:
{
  owner = "deferred artifact fixture";
  buildEntries = { };
  artifacts = [
    {
      name = "deferred";
      path = pkgs.artifact;
    }
  ];
}
