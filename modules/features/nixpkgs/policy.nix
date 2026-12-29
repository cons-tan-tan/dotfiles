{ lib, ... }:
{
  flake.modules.homeManager.home-base = {
    key = __curPos.file + "#homeManager.home-base";
    options.dotfiles.unfreePackages = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Unfree package names required by the selected home features.";
    };
  };
}
