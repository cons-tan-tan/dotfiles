{ self, ... }@args:
let
  pins = (import ./.tack) { overrides = args.tackOverrides or { }; };
  sources = removeAttrs pins [
    "__functor"
    "_meta"
    "_patched"
  ];
  inputs = sources // {
    inherit (pins) _meta;
    # flake-parts derives per-system inputs' from self.inputs.
    self = self // {
      inputs = sources;
    };
  };
in
inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)
