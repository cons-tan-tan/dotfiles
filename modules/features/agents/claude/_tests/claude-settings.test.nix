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
  sharedSettings = flake.homeConfigurations."constantan@linux-x86_64".config.dotfiles.claude.settings;
  settingsLib = import ../_lib/settings.nix {
    inherit lib commandPolicy;
    settings = sharedSettings;
  };
  settings = settingsLib.mkSettings { };
  wslSettings = settingsLib.mkSettings {
    wslUserProfile = "/mnt/c/Users/test-user";
  };
  windowsSettings = settingsLib.mkSettings { forWindows = true; };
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

  testWindowsRetainsOnlySharedPermissions = {
    expr = windowsSettings.permissions;
    expected = sharedSettings.permissions;
  };

  testWindowsDoesNotAutoApproveBash = {
    expr = lib.any (lib.hasPrefix "Bash(") windowsSettings.permissions.allow;
    expected = false;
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
      guardCommand = "/store/guard --policy /store/policy";
      hooksFor = options: (fixture.mkSettings ({ inherit guardCommand; } // options)).hooks;
      resumeHook = event: "resume ${event}";
      guard = (handler guardCommand) // {
        matcher = "Bash";
      };
      guarded = shared // {
        PreToolUse = [ guard ] ++ shared.PreToolUse;
      };
    in
    {
      expr = {
        configuredPreToolUse = (settingsLib.mkSettings { inherit guardCommand; }).hooks.PreToolUse;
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
        configuredPreToolUse = [ guard ] ++ (sharedSettings.hooks.PreToolUse or [ ]);
        posix = guarded;
        wsl = guarded // {
          SessionStart = [ (handler "resume SessionStart") ] ++ shared.SessionStart;
          UserPromptSubmit = [ (handler "resume UserPromptSubmit") ] ++ shared.UserPromptSubmit;
        };
        windows = shared;
      };
    };
}
