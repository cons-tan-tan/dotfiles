{ pkgs }:
{
  nativeBuildInputs = [
    pkgs.jq
    pkgs.yq-go
  ];
  environment = { };
  requiredEnvironment = [ ];
}
