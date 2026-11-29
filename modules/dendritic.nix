{ inputs, lib, ... }:
{
  # Named modules wrap their fragments anonymously. Feature fragments supply a
  # source-specific Nix module key so shared imports apply once; contributors
  # to the same named module must keep distinct keys.
  # https://github.com/hercules-ci/flake-parts/issues/299
  imports = [ inputs.flake-file.flakeModules.dendritic ];

  # The dendritic module adds bootstrap inputs by default. Tack supplies them
  # before mkFlake evaluates this module.
  flake-file.inputs = lib.mkForce { };
  flake-file.outputs = "default";
}
