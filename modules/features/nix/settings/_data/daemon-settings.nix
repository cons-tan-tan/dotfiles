{ username }:
let
  cache = import ../_interface;
in
{
  # Let the daemon recover before a fast build can exhaust the filesystem;
  # the growth timer remains the normal, less urgent cleanup path.
  minFreeBytes = 32 * 1024 * 1024 * 1024;
  maxFreeBytes = 64 * 1024 * 1024 * 1024;

  extraTrustedUsers = [
    username
  ];

  extraSubstituters = cache.substituters;
  extraTrustedSubstituters = cache.substituters;
  extraTrustedPublicKeys = cache.trustedPublicKeys;
}
