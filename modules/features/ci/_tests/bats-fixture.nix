{
  cacheSettings,
  pkgs,
}:
{
  nativeBuildInputs = [
    pkgs.yq-go
  ];
  environment = {
    CACHE_NIX_COMMUNITY_SUBSTITUTER = cacheSettings.nixCommunitySubstituter;
    CACHE_NIX_COMMUNITY_TRUSTED_PUBLIC_KEY = cacheSettings.nixCommunityTrustedPublicKey;
    CACHE_TACK_SUBSTITUTER = cacheSettings.tackSubstituter;
    CACHE_TACK_TRUSTED_PUBLIC_KEY = cacheSettings.tackTrustedPublicKey;
    CACHE_NUMTIDE_SUBSTITUTER = cacheSettings.numtideSubstituter;
    CACHE_NUMTIDE_TRUSTED_PUBLIC_KEY = cacheSettings.numtideTrustedPublicKey;
  };
  requiredEnvironment = [
    "CACHE_NIX_COMMUNITY_SUBSTITUTER"
    "CACHE_NIX_COMMUNITY_TRUSTED_PUBLIC_KEY"
    "CACHE_TACK_SUBSTITUTER"
    "CACHE_TACK_TRUSTED_PUBLIC_KEY"
    "CACHE_NUMTIDE_SUBSTITUTER"
    "CACHE_NUMTIDE_TRUSTED_PUBLIC_KEY"
  ];
}
