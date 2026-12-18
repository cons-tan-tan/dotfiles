{
  ciCheck,
  mkProject,
  pkgs,
}:
mkProject {
  name = "sleepctl";
  root = ../_packages/sleepctl;
  ciTargets = ciCheck.targets.darwin "rust-and-bats";
  enabled = pkgs.stdenv.hostPlatform.isDarwin;
  clippyFlags = [ "--all-targets" ];
}
