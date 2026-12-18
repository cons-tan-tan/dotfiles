{ ciCheck, mkProject }:
mkProject {
  name = "sleepctl";
  root = ../_packages/sleepctl;
  ciTargets = ciCheck.targets.darwin "rust-and-bats";
  platformPredicate = platform: platform.isDarwin;
  clippyFlags = [ "--all-targets" ];
}
