let
  openpgpSigning = {
    format = "openpgp";
    key = "6250E02A31E09AFE";
    signByDefault = true;
  };

  gitConfig =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      commitTemplate = pkgs.writeText "git-commit-template" ''

        # prefix(optional scope): description

        # ==== prefix ====
        # feat: 新しい機能
        # fix: バグの修正
        # docs: ドキュメントのみの変更
        # style: フォーマットの変更
        # refactor: リファクタリングのための変更
        # perf: パフォーマンスの改善のための変更
        # test: テスト関連
        # build: ビルドシステムや外部依存に関する変更
        # ci: CI用の設定やスクリプトに関する変更
        # chore: その他の変更
        # revert: 以前のコミットに復帰
      '';

      ignores = [
        ".vscode"
        ".idea"
        ".direnv"
        ".envrc"
        ".envrc.local"
        ".nix-local/"
        ".venv"
        ".ruff.toml"
        "docker-compose.override.yml"
        "CLAUDE.local.md"
        "**/.claude/settings.local.json"
        "**/.claude/worktrees/"
        "*.local.bak"
        ".DS_Store"
        "__MACOSX/"
        ".AppleDouble"
        ".LSOverride"
        "Icon\r"
        "._*"
        ".DocumentRevisions-V100"
        ".fseventsd"
        ".Spotlight-V100"
        ".TemporaryItems"
        ".Trashes"
        ".VolumeIcon.icns"
        ".com.apple.timemachine.donotpresent"
        ".AppleDB"
        ".AppleDesktop"
        "Network Trash Folder"
        "Temporary Items"
        ".apdisk"
      ];

      settings = {
        user = {
          name = "cons-tan-tan";
          email = "132136681+cons-tan-tan@users.noreply.github.com";
        };
        core = {
          editor = lib.getExe pkgs.neovim;
          autocrlf = "input";
        };
        init.defaultBranch = "main";
        commit = {
          cleanup = "strip";
          template = toString commitTemplate;
        };
        gpg = { };
        wt.basedir = ".worktrees";
        url."https://github.com/".insteadOf = [
          "git@github.com:"
          "ssh://git@github.com/"
        ];
      };

      # Integrated WSL adds SSH signing to programs.git.settings. Windows uses Gpg4win.
      windowsSettings = lib.recursiveUpdate settings {
        user.signingkey = openpgpSigning.key;
        core = {
          editor = "zed --wait";
          autocrlf = "true";
        };
        commit = {
          template = "C:/Users/${config.dotfiles.platform.windows.username}/.gitconfig.d/commit-template";
          gpgsign = openpgpSigning.signByDefault;
        };
        tag.gpgsign = openpgpSigning.signByDefault;
        gpg = {
          program = "C:/Program Files/GnuPG/bin/gpg.exe";
          inherit (openpgpSigning) format;
        };
      };
      gitIni = pkgs.writeText "windows-gitconfig" (lib.generators.toGitINI windowsSettings);
      gitIgnore = pkgs.writeText "windows-gitignore-global" (lib.concatStringsSep "\n" ignores);
    in
    {
      home.packages = [ pkgs.git-cliff ];
      programs.git = {
        enable = true;
        inherit settings ignores;
      };

      dotfiles.windows.deployments = lib.mkIf config.dotfiles.platform.windows.enable {
        git = {
          directories = [
            ".gitconfig.d"
            ".config/git"
          ];
          files = [
            {
              source = toString gitIni;
              destination = ".gitconfig";
            }
            {
              source = toString commitTemplate;
              destination = ".gitconfig.d/commit-template";
            }
            {
              source = toString gitIgnore;
              destination = ".config/git/ignore";
            }
          ];
        };
      };
    };
in
{
  flake.modules.homeManager.git = {
    key = "modules/features/git/default.nix#homeManager.git";
    imports = [ gitConfig ];
    dotfiles.cliTools = [
      {
        id = "git";
        nix.route = "programs";
        winget = {
          packageId = "Git.Git";
          elevated = true;
          description = "Git for Windows";
        };
      }
    ];
    dotfiles.agentCommandPolicyContributions = [
      {
        owner = "feature/git";
        policy.commands.git = {
          clone = true;
          commit = true;
        };
      }
    ];
  };

  flake.modules.homeManager.git-signing-openpgp = {
    key = "modules/features/git/default.nix#homeManager.git-signing-openpgp";
    programs.git.signing = openpgpSigning;
  };
}
