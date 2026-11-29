{ inputs, ... }:
{
  # nixd consumes the root flake-parts option declarations through
  # `flake.debug.options`.
  debug = true;

  flake.modules.homeManager.nix-default = { pkgs, ... }: {
    key = "modules/features/nix/default.nix#homeManager.nix-default";
    imports = [ inputs.nix-index-database.homeModules.default ];
    programs = {
      devenv.enable = true;
      nix-index-database.comma.enable = true;
    };
    home.packages = [ pkgs.nixd ];
  };
}
