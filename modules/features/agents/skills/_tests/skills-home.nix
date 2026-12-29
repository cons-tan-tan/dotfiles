{ inputs, lib }:
let
  homes = import ../../../checks/_lib/eval/home-fixture.nix {
    inherit inputs lib;
    files = [
      ../../../platform/context.nix
      ../../../windows/options.nix
      ../options.nix
      ../default.nix
    ];
  };
  inherit (homes) hm;
in
{
  inherit hm;
  skillsConfig =
    modules:
    (homes.mkHome (
      [
        hm.platform-context
        hm.home-base
        hm.agent-skills-consumer
      ]
      ++ modules
    )).config;
}
