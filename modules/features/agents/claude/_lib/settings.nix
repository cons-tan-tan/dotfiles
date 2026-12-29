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
      guardCommand ? null,
      resumeHook ? null,
    }:
    let
      commandPermissions =
        if forWindows then
          { }
        else if commandPolicy == null then
          throw "Claude settings require the merged agent command policy for non-Windows targets"
        else
          commandPolicy.mkClaudePermissions { };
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
          PreToolUse = lib.optional (!forWindows && guardCommand != null) {
            matcher = "Bash";
            hooks = [ (commandHook guardCommand) ];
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
