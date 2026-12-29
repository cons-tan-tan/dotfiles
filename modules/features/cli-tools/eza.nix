{
  flake.modules.homeManager.cli-tools = {
    key = __curPos.file + "#homeManager.cli-tools";
    dotfiles.cliTools = [
      {
        id = "eza";
        nix = {
          route = "home-packages";
          nixpkgsAttr = "eza";
        };
        winget = {
          packageId = "eza-community.eza";
          description = "eza";
        };
      }
    ];
    dotfiles.agentCommandPolicyContributions = [
      {
        owner = "feature/cli-tools/eza";
        policy.commands.eza = true;
      }
    ];
  };
}
