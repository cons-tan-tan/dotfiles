let
  pin = builtins.fromJSON (builtins.readFile ./_overlays/pin.json);
in
{
  inherit pin;
  mkOverlay =
    { mkPinnedAsset }:
    import ./_overlays { inherit mkPinnedAsset pin; };
}
