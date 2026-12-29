{
  lib,
  pkgs,
}:
let
  ghApiGet = pkgs.dotfilesPackages.gh-api-get;
in
{
  group = "safeFetch";
  environment = {
    GH_API_GET_EXTENSION_ROOT = ghApiGet;
    GH_API_GET_PUBLIC_BIN = lib.getExe ghApiGet;
  };
  testFiles = [ ./gh-api-get.bats ];
}
