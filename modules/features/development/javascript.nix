{
  flake.modules.homeManager.development-javascript =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.development-javascript";

      home.packages = [
        pkgs.ni
        pkgs.pnpm
      ];
    };
}
