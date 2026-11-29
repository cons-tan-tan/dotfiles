{ pkgs }:
let
  family = import ../_packages/herdr {
    inherit (pkgs) callPackage;
    agentSource = {
      src = ./.;
      version = "1.2.3";
    };
    release = {
      src = ./herdr-package.test.nix;
      version = "1.2.4";
      platforms = [ pkgs.stdenv.hostPlatform.system ];
      updateScript = [
        "tack"
        "update"
        "herdr"
      ];
    };
  };
in
{
  testHerdrUsesEachArtifactsOwnVersion = {
    expr = [
      family.package.version
      family.agent.plugin.name
      family.agent.skill.name
      family.integrations.claude.name
    ];
    expected = [
      "1.2.4"
      "herdr-agent-plugin-1.2.3"
      "herdr-agent-skill-1.2.3"
      "herdr-claude-integration-1.2.4"
    ];
  };
}
