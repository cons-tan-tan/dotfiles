{
  lib,
  pkgs,
}:
let
  ghApiGet = pkgs.dotfilesPackages.gh-api-get;
in
{
  group = "safeFetch";
  nativeBuildInputs = [ ghApiGet ];
  environment = {
    GH_API_GET_EXTENSION_ROOT = ghApiGet;
    GH_API_GET_PUBLIC_BIN = lib.getExe ghApiGet;
  };
  testFiles = [ "modules/features/git/gh/_tests/gh-api-get.bats" ];
}
