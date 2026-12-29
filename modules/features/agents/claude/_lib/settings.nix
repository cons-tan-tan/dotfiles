{
  lib,
  settings,
  commandPolicy ? null,
}:
{
  mkSettings =
    {
      forWindows ? false,
      wslUserProfile ? null,
      resumeHook ? null,
    }:
    let
      posixPolicy =
        if forWindows then
          null
        else if (commandPolicy.guardHook.command or null) == null then
          throw "Claude settings require the merged agent command policy for non-Windows targets"
        else
          commandPolicy;
      commandPermissions = if posixPolicy == null then { } else posixPolicy.mkClaudePermissions { };
      commandHook = command: {
        type = "command";
        inherit command;
        timeout = 10;
      };
      generatedHooks =
        lib.optionalAttrs (!forWindows && resumeHook != null) (
          lib.genAttrs [ "SessionStart" "UserPromptSubmit" ] (event: [
            { hooks = [ (commandHook (resumeHook event)) ]; }
          ])
        )
        // {
          PreToolUse = lib.optional (posixPolicy != null) {
            matcher = "Bash";
            hooks = [ (commandHook posixPolicy.guardHook.command) ];
          };
        };
    in
    settings
    // {
      env =
        settings.env
        // lib.optionalAttrs (wslUserProfile != null) {
          # Claude Code 2.1.212 otherwise queries USERPROFILE through PowerShell.
          # https://github.com/anthropics/claude-code/issues/619#issuecomment-4106944524
          USERPROFILE = wslUserProfile;
        };
      permissions =
        settings.permissions
        // lib.mapAttrs (
          name: additions: (settings.permissions.${name} or [ ]) ++ additions
        ) commandPermissions;
      hooks = lib.zipAttrsWith (_: builtins.concatLists) [
        generatedHooks
        (settings.hooks or { })
      ];
      "$schema" = "https://json.schemastore.org/claude-code-settings.json";
    };
}
