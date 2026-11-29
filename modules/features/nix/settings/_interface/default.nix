let
  caches = builtins.fromJSON (builtins.readFile ./caches.json);
in
{
  substituters = map (cache: cache.url) caches;
  trustedPublicKeys = map (cache: cache.publicKey) caches;
}
