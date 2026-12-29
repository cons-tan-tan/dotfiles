{
  lib,
  pkgs,
}:
{
  group = "safeFetch";
  environment.CURL_FETCH_PUBLIC_BIN = lib.getExe pkgs.dotfilesPackages.curl-fetch;
  testFiles = [ ./curl-fetch.bats ];
}
