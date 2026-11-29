{
  gitMinimal,
  jq,
  nix,
  nix-update,
  perl,
  ripgrep,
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
    perl
    ripgrep
    tack
  ];
  text = builtins.readFile ./update.sh;
}
