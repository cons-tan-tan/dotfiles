{
  callPackage,
  release,
  agentSource,
}:
let
  callFamilyPart =
    path: args:
    removeAttrs (callPackage path args) [
      "override"
      "overrideDerivation"
    ];
  package = callPackage ./package.nix { inherit release; };
in
{
  inherit package;

  agent = callFamilyPart ./agent-artifacts.nix {
    inherit (agentSource) src version;
    inherit (release) platforms;
  };

  integrations = callFamilyPart ./integrations.nix {
    herdr = package;
    inherit (release) platforms version;
  };

  wrappedPackage = callPackage ./wrapped-package.nix {
    herdr = package;
  };
}
