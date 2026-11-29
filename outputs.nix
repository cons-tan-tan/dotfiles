{ self, ... }@args:
let
  pins = (import ./.tack) { overrides = args.tackOverrides or { }; };
  inputs =
    removeAttrs pins [
      "__functor"
      "_patched"
    ]
    // {
      inherit self;
    };
in
inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)
