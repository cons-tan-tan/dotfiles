{ pkgs }:
{
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.procps
    pkgs.python3
    pkgs.util-linux
    pkgs.uv
  ];
  environment = { };
  requiredEnvironment = [ ];
}
