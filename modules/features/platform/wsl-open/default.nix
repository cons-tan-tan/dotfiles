{
  flake.modules.homeManager.platform-wsl-open =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.platform-wsl-open";

      home.packages = [ pkgs.dotfilesPackages.wsl-open ];
      home.sessionVariables.BROWSER = "wsl-open";
    };
}
