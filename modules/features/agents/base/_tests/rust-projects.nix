{
  ciCheck,
  mkProject,
  pkgs,
}:
let
  packageSources = import ../_interface/package-sources.nix;
in
[
  (mkProject {
    name = "agent-config-helper";
    root = packageSources.configHelper;
  })
  (mkProject {
    name = "agent-command-guard";
    root = packageSources.commandGuard;
    package = pkgs.dotfilesPackages.agent-command-guard;
    subject = "agentCommandGuard";
  })
  {
    # shellfirm is built from an upstream source, but its vendored lockfile is
    # kept here so the same reproducible RustSec gate covers the dependency set.
    name = "shellfirm";
    manifest = null;
    ciTargets = ciCheck.targets.both "rust-and-bats";
    platformPredicate = _platform: true;
    advisoryOnly = true;
    lock = {
      owner = "shellfirm";
      path = "modules/features/agents/base/_packages/shellfirm/Cargo.lock";
      ignoredAdvisories = [ ];
    };
    packages = { };
    subjects = { };
    buildVariants = [ ];
    clippyVariants = [ ];
  }
]
