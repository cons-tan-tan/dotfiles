{
  lib,
  makeBinaryWrapper,
  nh,
  symlinkJoin,
  osFlake ? null,
  homeFlake ? null,
  darwinFlake ? null,
}:
let
  defaults = lib.filterAttrs (_: value: value != null) {
    NH_OS_FLAKE = osFlake;
    NH_HOME_FLAKE = homeFlake;
    NH_DARWIN_FLAKE = darwinFlake;
  };
  flags = lib.mapAttrsToList (
    name: value: "--set-default ${name} ${lib.escapeShellArg value}"
  ) defaults;
in
if defaults == { } then
  nh
else
  symlinkJoin {
    inherit (nh) pname version meta;
    paths = [ nh ];
    nativeBuildInputs = [ makeBinaryWrapper ];
    postBuild = ''
      wrapProgram "$out/bin/nh" ${lib.concatStringsSep " " flags}
    '';
  }
