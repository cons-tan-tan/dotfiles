{
  flake.modules.homeManager.development-python =
    { pkgs, ... }:
    {
      key = __curPos.file + "#homeManager.development-python";

      home.packages = [
        pkgs.uv
        pkgs.ruff
        pkgs.ty
        pkgs.basedpyright
      ];
    };
}
