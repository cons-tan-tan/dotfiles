{ pkgs }:
let
  lock = pkgs.lib.importJSON ../../../../.tack/pins.lock.json;
in
{
  testBeeSkillsMatchPackageVersion = {
    expr = lock."$declared".bee-src;
    expected = "github:nulab/bee/v${pkgs.dotfilesPackages.bee.version}";
  };

  testDifitSkillMatchesPackageVersion = {
    expr = lock."$declared".difit-src;
    expected = "github:yoshiko-pg/difit/v${pkgs.dotfilesPackages.difit.version}";
  };
}
