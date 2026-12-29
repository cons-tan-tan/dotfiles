{ inputs, ... }:
{
  flake.modules.homeManager.agent-hunk = {
    key = __curPos.file + "#homeManager.agent-hunk";
    dotfiles.agentSkillContributions = [
      {
        name = "hunk-review";
        provenance = "external";
        definition.root = inputs.hunk.outPath + "/packages/hunk/skills/hunk-review";
      }
    ];
  };
}
