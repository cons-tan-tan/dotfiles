{
  gitMinimal,
  jq,
  nix,
  nodejs_24,
  yq-go,
  tack,
  writeShellApplication,
}:
writeShellApplication {
  name = "update-bee";
  runtimeInputs = [
    gitMinimal
    jq
    nix
    nodejs_24
    yq-go
    tack
  ];
  text = builtins.readFile ./update.sh;
}
