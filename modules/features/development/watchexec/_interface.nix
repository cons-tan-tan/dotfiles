let
  pin = builtins.fromJSON (builtins.readFile ./_overlays/pin.json);
in
{
  inherit pin;
  overlay = import ./_overlays { inherit pin; };
}
