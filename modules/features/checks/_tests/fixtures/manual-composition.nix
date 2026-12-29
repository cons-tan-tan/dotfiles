{
  artifact,
  ciCheck,
  lib,
  repoRoot,
}:
ciCheck.composeBuildProducers {
  producers = import ../../_interface/manual.nix {
    inherit ciCheck lib repoRoot;
    descriptors = _: [ ./deferred-artifact.nix ];
    currentTargets = { };
    flake = { };
    inputs = { };
    pkgs = {
      inherit artifact;
      stdenv.hostPlatform.isLinux = true;
    };
    username = "test";
  };
}
