{ lib, flake }:
let
  dotfiles = flake.homeConfigurations."constantan@linux-x86_64".config.dotfiles;
  commandPolicy = dotfiles.agentCommandPolicyCompiled;
  sharedSettings = dotfiles.claude.settings;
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
        additions:
        let
          fixture = withPolicy {
            guardHook.command = "guard";
            mkClaudePermissions = _: additions;
          };
        in
        (fixture.mkSettings { }).permissions;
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
      fixtureGuard = "/store/guard --policy /store/policy";
      fixture = import ../_lib/settings.nix {
        inherit lib;
        commandPolicy = commandPolicy // {
          guardHook.command = fixtureGuard;
        };
        settings.hooks = shared;
      };
      hooksFor = options: (fixture.mkSettings options).hooks;
      resumeHook = event: "resume ${event}";
      guard = command: (handler command) // { matcher = "Bash"; };
      guarded = shared // {
        PreToolUse = [ (guard fixtureGuard) ] ++ shared.PreToolUse;
      };
    in
    {
      expr = {
        configuredPreToolUse = settings.hooks.PreToolUse;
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
        configuredPreToolUse = [
          (guard commandPolicy.guardHook.command)
        ]
        ++ (sharedSettings.hooks.PreToolUse or [ ]);
        posix = guarded;
        wsl = guarded // {
          SessionStart = [ (handler "resume SessionStart") ] ++ shared.SessionStart;
          UserPromptSubmit = [ (handler "resume UserPromptSubmit") ] ++ shared.UserPromptSubmit;
        };
        windows = shared;
      };
    };
}
