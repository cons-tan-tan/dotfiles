{
  ghApiGet,
  hostPlatform,
  inputs,
  lib,
  pinVersion,
  pkgs,
  releaseFor,
  tack,
  tackUpdate,
}:
let
  base = import ../base/_interface/package-sources.nix;
  herdr = import ../herdr/_packages/herdr {
    inherit (pkgs) callPackage;
    release = releaseFor "herdr";
    agentSource = {
      src = inputs.herdr-src;
      version = pinVersion "herdr-src";
    };
  };
in
{
  agent-browser = pkgs.callPackage ../browser/_packages/agent-browser {
    agentBrowserSource = inputs.agent-browser-skill;
    release = releaseFor "agent-browser";
  };
  agent-command-guard = pkgs.callPackage base.commandGuard { };
  agent-slack = pkgs.callPackage ../slack/_packages/agent-slack {
    release = releaseFor "agent-slack";
  };
  bee = pkgs.callPackage ../bee/_packages/bee { inherit tack; };
  claude-code = import ../claude/_packages/claude-code {
    inherit (pkgs) callPackage;
    claudeCode = pkgs.claude-code;
    herdrPlugin = herdr.agent.plugin;
    schemaUpdateScript = tackUpdate "schemastore";
  };
  codex = import ../codex/_packages/codex {
    inherit (pkgs) callPackage codex;
  };
  difit = pkgs.callPackage ../difit/_packages/difit {
    inherit tack;
    difitSource = inputs.difit-src;
  };
  inherit herdr;
  hunk = import ../hunk/_packages/hunk {
    inherit (pkgs) stdenv;
    hunkInput = inputs.hunk;
  };
  modern-web-guidance = pkgs.callPackage ../modern-web-guidance/_packages/modern-web-guidance { };
  pi = import ../pi/_packages/pi {
    inherit (pkgs) callPackage pi;
  };
  shellfirm = pkgs.callPackage base.shellfirm { inherit ghApiGet; };
}
// lib.optionalAttrs hostPlatform.isDarwin {
  codex-app = pkgs.callPackage ../codex/_packages/codex-app { };
}
