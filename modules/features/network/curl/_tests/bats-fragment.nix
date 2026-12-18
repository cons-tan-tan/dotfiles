{
  lib,
  pkgs,
}:
{
  group = "safeFetch";
  environment.CURL_FETCH_PUBLIC_BIN = lib.getExe pkgs.dotfilesPackages.curl-fetch;
  testFiles = [ "modules/features/network/curl/_tests/curl-fetch.bats" ];
}
