{
  flake.modules.homeManager.cloud-cloudflare =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.cloud-cloudflare";

      home.packages = [ pkgs.cf ];
    };
}
