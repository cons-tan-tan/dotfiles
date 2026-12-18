{
  perSystem =
    { pkgs, ... }:
    let
      appSet = import ./_interface/app-set.nix { inherit pkgs; };
    in
    {
      inherit (appSet) apps;
      dotfiles.appValidationSets = [ appSet.validationsByName ];
    };
}
