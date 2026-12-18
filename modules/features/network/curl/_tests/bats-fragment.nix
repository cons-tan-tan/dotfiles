{
  lib,
  pkgs,
}:
let
  curlFetch = pkgs.dotfilesPackages.curl-fetch;
in
{
  group = "safeFetch";
  nativeBuildInputs = [ curlFetch ];
  environment = {
    CURL_FETCH_PUBLIC_BIN = lib.getExe curlFetch;
  };
  testFiles = [ "modules/features/network/curl/_tests/curl-fetch.bats" ];
}
