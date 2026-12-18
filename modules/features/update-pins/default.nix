{
  perSystem =
    { pkgs, ... }:
    let
      appSet = (import ./_interface).mkAppSet { inherit pkgs; };
    in
    {
      inherit (appSet) apps;
      dotfiles.appValidationSets = [ appSet.validationsByName ];
    };
}
