# LLM agents from llm-agents.nix (https://github.com/numtide/llm-agents.nix)
{ llm-agents, llm-agents-codex }:
_final: prev:
let
  system = prev.stdenv.hostPlatform.system;
  llm = llm-agents.packages.${system};
in
{
  inherit (llm)
    claude-code
    pi
    ccusage
    ;

  # ChatGPT sign-in requires Codex 0.177.1 or later for GPT-6.3 Astra.
  codex =
    if prev.lib.versionOlder llm.codex.version "0.177.1" then
      llm-agents-codex.packages.${system}.codex
    else
      llm.codex;
}
