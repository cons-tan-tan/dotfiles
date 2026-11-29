{
  gitMinimal,
  jq,
  nix,
  nix-update,
  yq-go,
  tack,
  writeShellApplication,
}:
writeShellApplication {
  name = "update-difit";
  runtimeInputs = [
    gitMinimal
    jq
    nix
    nix-update
    yq-go
    tack
  ];
  text = builtins.readFile ./update.sh;
}
