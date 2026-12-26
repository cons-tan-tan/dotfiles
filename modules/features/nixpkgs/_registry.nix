# Build feature-owned packages here so the overlay can reject namespace
# collisions before exposing the single dotfilesPackages registry.
{
  hostPlatform,
  inputs,
  lib,
  pkgs,
}:
let
  tack = inputs.tack.packages.${hostPlatform.system}.default;
  tackUpdate = name: [
    (lib.getExe tack)
    "update"
    name
  ];
  pinVersion =
    name:
    let
      pin = inputs._meta.${name};
    in
    pin.version or "0.0.0+${pin.rev or "unversioned"}";
  releaseFor =
    group:
    let
      pin = "${group}-${hostPlatform.system}";
      # Downstream follows replace the metadata, but platform membership belongs to this pinset.
      assets = lib.filterAttrs (_: meta: meta.group or null == group && meta.type == "fixed") (
        builtins.intersectAttrs inputs._meta (import ../../../.tack)._meta
      );
    in
    {
      src = inputs.${pin};
      version = pinVersion pin;
      platforms = map (lib.removePrefix "${group}-") (builtins.attrNames assets);
      updateScript = tackUpdate group;
    };
  agentPackageSources = import ../agents/_interface/package-sources.nix;
  ciPackageSources = import ../ci/_interface/package-sources.nix;
  networkPackageSources = import ../network/_interface/package-sources.nix;
  platformPackageSources = import ../platform/_interface/package-sources.nix;
  securityPackageSources = import ../security/_interface/package-sources.nix;
  gitPackageSources = import ../git/_interface/package-sources.nix;
  safeFetch = pkgs.callPackage networkPackageSources.safeFetch { };
  ghApiGet = pkgs.callPackage gitPackageSources.ghApiGet {
    safeFetchCore = safeFetch.core;
  };
  codex = import agentPackageSources.codex {
    inherit (pkgs) callPackage;
    inherit (pkgs) codex;
  };
  herdr = import agentPackageSources.herdr {
    inherit (pkgs) callPackage;
    release = releaseFor "herdr";
    agentSource = {
      src = inputs.herdr-src;
      version = pinVersion "herdr-src";
    };
  };
  pi = import agentPackageSources.pi {
    inherit (pkgs) callPackage pi;
  };
in
{
  agent-browser = pkgs.callPackage agentPackageSources.browser {
    agentBrowserSource = inputs.agent-browser-skill;
    release = releaseFor "agent-browser";
  };
  agent-command-guard = pkgs.callPackage agentPackageSources.commandGuard { };
  agent-slack = pkgs.callPackage agentPackageSources.slack {
    release = releaseFor "agent-slack";
  };
  bee = pkgs.callPackage agentPackageSources.bee { inherit tack; };
  claude-code = import agentPackageSources.claudeCode {
    inherit (pkgs) callPackage;
    claudeCode = pkgs.claude-code;
    herdrPlugin = herdr.agent.plugin;
    schemaUpdateScript = tackUpdate "schemastore";
  };
  difit = pkgs.callPackage agentPackageSources.difit {
    inherit tack;
    difitSource = inputs.difit-src;
  };
  curl-fetch = safeFetch.curlFetch;
  gh-api-get = ghApiGet;
  gh-pr-artifact = pkgs.callPackage gitPackageSources.ghPrArtifact {
    release = releaseFor "gh-pr-artifact";
  };
  gha-diag = pkgs.callPackage ciPackageSources.ghaDiag { };
  ghq-fetch-all = pkgs.callPackage gitPackageSources.ghqFetchAll { };
  hunk = import agentPackageSources.hunk {
    inherit (pkgs) stdenv;
    hunkInput = inputs.hunk;
  };
  modern-web-guidance = pkgs.callPackage agentPackageSources.modernWebGuidance { };
  shellfirm = pkgs.callPackage agentPackageSources.shellfirm { inherit ghApiGet; };
  inherit (pkgs) zizmor;

  inherit
    codex
    herdr
    pi
    ;
}
// lib.optionalAttrs hostPlatform.isLinux {
  oo7-dpapi-bridge = pkgs.callPackage securityPackageSources.oo7DpapiBridge { };
  wsl-dpapi = pkgs.callPackage securityPackageSources.wslDpapi { };
  wsl-open = pkgs.callPackage platformPackageSources.wslOpen { };
  wsl-set-ssh-auth-sock = pkgs.callPackage securityPackageSources.wslSetSshAuthSock { };
}
// lib.optionalAttrs hostPlatform.isDarwin {
  codex-app = pkgs.callPackage agentPackageSources.codexApp { };
  sleepctl = pkgs.callPackage platformPackageSources.sleepctl { };
}
