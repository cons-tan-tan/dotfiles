{ pkgs, npmPackage }:
{
  nix = pkgs.writeShellApplication {
    name = "nix";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      [[ $# == 4 && $1 == store && $2 == prefetch-file && $3 == --json &&
        $4 == "https://registry.npmjs.org/${npmPackage}/latest" ]]
      jq -n --arg storePath "$UPDATE_METADATA" '{storePath: $storePath}'
    '';
  };
  tack = pkgs.writeShellApplication {
    name = "tack";
    runtimeInputs = [
      pkgs.jq
      pkgs.yq-go
    ];
    text = ''
      PIN="$2" yq -o=json '.inputs[strenv(PIN)].url' .tack/pins.toml |
        jq -c --args '$ARGS.positional + [.]' -- tack "$@" >>"$UPDATE_CALLS"
    '';
  };
}
