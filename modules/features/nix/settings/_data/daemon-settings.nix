{ username }:
let
  cache = import ../_interface;
in
{
  # Let the daemon recover before a fast build can exhaust the filesystem;
  # the growth timer remains the normal, less urgent cleanup path.
  min-free = 32 * 1024 * 1024 * 1024;
  max-free = 64 * 1024 * 1024 * 1024;

  extra-trusted-users = [ username ];

  extra-substituters = cache.substituters;
  extra-trusted-substituters = cache.substituters;
  extra-trusted-public-keys = cache.trustedPublicKeys;
}
