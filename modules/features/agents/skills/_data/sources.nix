# デプロイ対象skillの宣言。CLIやappなど別の責務も持つskillは、
# この共有catalogではなく所有featureからagentSkillContributionsへ寄与する。
{ inputs }:
let
  inherit (inputs)
    anthropic-skills
    improve-skill
    yomiyasu
    ;
in
{
  frontend-design = {
    root = "${anthropic-skills}/skills/frontend-design";
  };

  improve = {
    root = "${improve-skill}/skills/improve";
  };

  yomiyasu = {
    root = "${yomiyasu}/skills/yomiyasu";
    # Keep command permissions in the shared agent policy.
    customization.frontmatter.excludeFields = [ "allowed-tools" ];
  };
}
