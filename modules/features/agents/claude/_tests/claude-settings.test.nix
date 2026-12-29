{ lib, flake }:
let
  commandPolicyInterface = import ../../base/_interface/command-policy.nix;
  evaluatedPolicy = lib.evalModules {
    modules = [
      commandPolicyInterface.options
      {
        agentCommandPolicy.commands = {
          ax = true;
          gh.api-get = true;
        };
      }
    ];
  };
  policy = evaluatedPolicy.config.agentCommandPolicy;
  commandPolicy = commandPolicyInterface.compiler {
    inherit lib;
    inherit (policy)
      commands
      shell
      shellfirm
      ;
  };
  settingsLib = import ../_lib/settings.nix {
    inherit lib commandPolicy;
    settings = flake.homeConfigurations."constantan@linux-x86_64".config.dotfiles.claude.settings;
  };
  settings = settingsLib.mkSettings { };
  wslSettings = settingsLib.mkSettings {
    wslUserProfile = "/mnt/c/Users/test-user";
  };
  windowsSettings = settingsLib.mkSettings { forWindows = true; };
  guardedSettings = settingsLib.mkSettings { guardCommand = "/store/guard --policy /store/policy"; };
  guardedWindowsSettings = settingsLib.mkSettings {
    forWindows = true;
    guardCommand = "/store/guard --policy /store/policy";
  };
in
{
  testConfiguredFetchCommandsStayAutoApproved = {
    expr = lib.sort builtins.lessThan (
      builtins.filter (
        permission:
        builtins.elem permission [
          "Bash(gh api-get *)"
          "Bash(curl-fetch *)"
          "Bash(ax *)"
        ]
      ) settings.permissions.allow
    );
    expected = [
      "Bash(ax *)"
      "Bash(gh api-get *)"
    ];
  };

  testRawCurlIsNotAutoApproved = {
    expr = builtins.elem "Bash(curl *)" settings.permissions.allow;
    expected = false;
  };

  testFdOptionPolicyDoesNotUseLossyClaudeGlobs = {
    expr = lib.any (lib.hasPrefix "Bash(fd ") settings.permissions.deny;
    expected = false;
  };

  testUserProfileIsAbsentByDefault = {
    expr = settings.env ? USERPROFILE;
    expected = false;
  };

  testWslUserProfileIsSetForClaude = {
    expr = wslSettings.env.USERPROFILE;
    expected = "/mnt/c/Users/test-user";
  };

  testWindowsDoesNotReceiveCommandPolicy = {
    expr = {
      hasBashAllow = lib.any (lib.hasPrefix "Bash(") windowsSettings.permissions.allow;
      hasCommandPolicyDeny = windowsSettings.permissions ? deny;
    };
    expected = {
      hasBashAllow = false;
      hasCommandPolicyDeny = false;
    };
  };

  testCommandPermissionsExtendOnlyTheirSharedLists =
    let
      permissions = {
        allow = [ "WebSearch" ];
        deny = [ "Read(.env)" ];
        ask = [ "Write(*)" ];
        defaultMode = "plan";
      };
      withPolicy =
        commandPolicy:
        import ../_lib/settings.nix {
          inherit lib commandPolicy;
          settings = { inherit permissions; };
        };
      extend =
        additions: ((withPolicy { mkClaudePermissions = _: additions; }).mkSettings { }).permissions;
    in
    {
      expr = {
        windows = ((withPolicy null).mkSettings { forWindows = true; }).permissions;
        empty = extend {
          allow = [ ];
          deny = [ ];
        };
        added = extend {
          allow = [ "Bash(ax *)" ];
          deny = [ "Bash(rm *)" ];
          ask = [ "Bash(git *)" ];
        };
      };
      expected = {
        windows = permissions;
        empty = permissions;
        added = permissions // {
          allow = permissions.allow ++ [ "Bash(ax *)" ];
          deny = permissions.deny ++ [ "Bash(rm *)" ];
          ask = permissions.ask ++ [ "Bash(git *)" ];
        };
      };
    };

  testGeneratedHooksPrecedeSharedHandlersAndKeepOtherEvents =
    let
      handler = command: {
        hooks = [
          {
            type = "command";
            inherit command;
            timeout = 10;
          }
        ];
      };
      shared = lib.genAttrs [ "Stop" "PreToolUse" "SessionStart" "UserPromptSubmit" ] (event: [
        (handler "shared ${event}")
      ]);
      fixture = import ../_lib/settings.nix {
        inherit lib commandPolicy;
        settings.hooks = shared;
      };
      hooksFor = options: (fixture.mkSettings ({ guardCommand = "guard"; } // options)).hooks;
      resumeHook = event: "resume ${event}";
      guarded = shared // {
        PreToolUse = [ ((handler "guard") // { matcher = "Bash"; }) ] ++ shared.PreToolUse;
      };
    in
    {
      expr = {
        posix = hooksFor { };
        wsl = hooksFor {
          inherit resumeHook;
          wslUserProfile = "/mnt/c/Users/test-user";
        };
        windows = hooksFor {
          inherit resumeHook;
          forWindows = true;
        };
      };
      expected = {
        posix = guarded;
        wsl = guarded // {
          SessionStart = [ (handler "resume SessionStart") ] ++ shared.SessionStart;
          UserPromptSubmit = [ (handler "resume UserPromptSubmit") ] ++ shared.UserPromptSubmit;
        };
        windows = shared;
      };
    };

  testGuardHookIsPosixOnlyAndKeepsTheExactCommand = {
    expr = {
      posix = guardedSettings.hooks.PreToolUse;
      windows = guardedWindowsSettings.hooks.PreToolUse;
    };
    expected = {
      posix = [
        {
          matcher = "Bash";
          hooks = [
            {
              type = "command";
              command = "/store/guard --policy /store/policy";
              timeout = 10;
            }
          ];
        }
      ];
      windows = [ ];
    };
  };
}
