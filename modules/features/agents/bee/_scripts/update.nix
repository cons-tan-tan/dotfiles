{
  gitMinimal,
  jq,
  nix,
  nodejs_24,
  perl,
  ripgrep,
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
    perl
    ripgrep
    tack
  ];
  text = builtins.readFile ./update.sh;
}
