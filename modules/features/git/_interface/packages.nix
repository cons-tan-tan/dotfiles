{
  pkgs,
  releaseFor,
  safeFetchCore,
}:
{
  gh-api-get = pkgs.callPackage ../gh/_packages/gh-api-get { inherit safeFetchCore; };
  gh-pr-artifact = pkgs.callPackage ../gh/_packages/gh-pr-artifact {
    release = releaseFor "gh-pr-artifact";
  };
  ghq-fetch-all = pkgs.callPackage ../ghq-sync/_packages/fetch-all { };
}
