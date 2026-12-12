{ lib }:
let
  overlayFor =
    version:
    (import ../_interface/overlays.nix).llmAgents {
      llm-agents.packages.test-system = {
        ccusage = "selected-ccusage";
        claude-code = "selected-claude-code";
        codex = { inherit version; };
        ignored = "selected-ignored";
        pi = "selected-pi";
      };
      llm-agents.packages.other-system = throw "unexpected host system";
      llm-agents-codex.packages.test-system.codex = "pinned-codex";
    };
  resultFor =
    version:
    overlayFor version { } {
      inherit lib;
      stdenv.hostPlatform.system = "test-system";
    };
  result = resultFor "0.175.0";
in
{
  testLlmAgentsOnlyExposeBridgedPackages = {
    expr = builtins.attrNames result;
    expected = [
      "ccusage"
      "claude-code"
      "codex"
      "pi"
    ];
  };

  testLlmAgentsUseHostSystemPackages = {
    expr = result;
    expected = {
      ccusage = "selected-ccusage";
      claude-code = "selected-claude-code";
      codex = "pinned-codex";
      pi = "selected-pi";
    };
  };

  testCodexReturnsToSharedPinWhenItCatchesUp = {
    expr = builtins.all (version: (resultFor version).codex == { inherit version; }) [
      "0.177.1"
      "0.178.0"
    ];
    expected = true;
  };
}
