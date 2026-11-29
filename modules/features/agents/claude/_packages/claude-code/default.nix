{
  callPackage,
  claudeCode,
  herdrPlugin,
  schemaUpdateScript,
}:
{
  package =
    (callPackage ./wrapped-package.nix {
      inherit claudeCode herdrPlugin;
    }).overrideAttrs
      (old: {
        passthru = (old.passthru or { }) // {
          updateScript = schemaUpdateScript;
          updateScriptName = "claude-code-settings-schema";
          updateScriptDescription = "Refresh the pinned Claude Code settings schema";
        };
      });
}
