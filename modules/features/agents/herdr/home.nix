{ inputs, ... }:
{
  flake.modules.homeManager.agent-herdr =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      isWsl = config.dotfiles.platform.environment == "wsl";
    in
    {
      key = "modules/features/agents/herdr/home.nix#homeManager.agent-herdr";

      home.packages =
        lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
          pkgs.herdr-desktop
          pkgs.herdr-core
        ]
        ++ lib.optional isWsl (
          pkgs.callPackage ./_packages/core.nix {
            src = inputs.herdr-core-src;
            wslPatch = inputs.herdr-core-wsl-patch;
          }
        );
      xdg.dataFile."herdr-agent-resume" = lib.mkIf isWsl {
        source = pkgs.callPackage ./_packages/resume-hooks.nix { src = inputs.herdr-agent-resume; };
      };

      # Herdr Core uses OSC 7 when Linux denies access to a foreground job's cwd.
      # chpwd also covers "cd repo && codex" before the next prompt.
      programs.zsh.initContent = lib.mkIf isWsl ''
        if [[ -n ''${HC_TERMINAL_ID-} ]]; then
          autoload -Uz add-zsh-hook
          _herdr_report_cwd() {
            [[ -t 1 && $PWD != *[[:cntrl:]]* ]] || return 0
            # WSL's zsh can append .localdomain to the name Core gets from gethostname().
            builtin printf '\e]7;kitty-shell-cwd://localhost%s\a' "$PWD"
          }
          add-zsh-hook precmd _herdr_report_cwd
          add-zsh-hook chpwd _herdr_report_cwd
        fi
      '';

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
