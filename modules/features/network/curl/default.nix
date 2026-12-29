{
  flake.modules.homeManager.network-curl = { pkgs, ... }: {
    key = __curPos.file + "#homeManager.network-curl";

    home.packages = [ pkgs.curl ];
  };
}
