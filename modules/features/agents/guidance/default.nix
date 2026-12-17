_:
let
  payload = import ./_interface/payload.nix;
in
{
  flake.modules.homeManager.agent-guidance = { config, lib, ... }: {
    key = "modules/features/agents/guidance/default.nix#homeManager.agent-guidance";
    config = lib.mkIf config.dotfiles.platform.windows.enable {
      dotfiles.windows.staticResources.guidance = {
        files = [
          {
            source = "${config.dotfiles.platform.source}/${payload.repositoryRelative.globalContext}";
            destination = ".claude/CLAUDE.md";
          }
        ];
        trees = [
          {
            source = toString config.home.file.".claude/rules".source;
            destination = ".claude/rules";
            excludes = [
              "nix.md"
              "nix.md.license"
              "python.md"
              "tools.md"
              "tools.md.license"
              "web-fetch.md"
              "web-fetch.md.license"
            ];
          }
        ];
      };
    };
  };
}
