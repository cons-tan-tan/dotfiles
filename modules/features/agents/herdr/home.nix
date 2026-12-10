{ inputs, ... }:
{
  flake.modules.homeManager.agent-herdr =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      key = "modules/features/agents/herdr/home.nix#homeManager.agent-herdr";

      home.packages =
        lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
          pkgs.herdr-desktop
          pkgs.herdr-core
        ]
        ++ lib.optional (config.dotfiles.platform.environment == "wsl") (
          pkgs.callPackage ./_packages/core.nix { }
        );
      xdg.dataFile."herdr-agent-resume" = lib.mkIf (config.dotfiles.platform.environment == "wsl") {
        source = pkgs.callPackage ./_packages/resume-hooks.nix { src = inputs.herdr-agent-resume; };
      };

      programs.herdr = {
        enable = true;
        package = pkgs.dotfilesPackages.herdr.wrappedPackage;
        settings = {
          onboarding = false;
          keys.prefix = "ctrl+a";
          ui.prompt_new_tab_name = false;
          experimental.kitty_graphics = true;
          # Codex の native session restore はこの gate が開いている時だけ走る。
          session.resume_agents_on_restore = true;
        };
      };
    };
}
