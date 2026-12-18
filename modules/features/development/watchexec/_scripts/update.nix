{
  coreutils,
  diffutils,
  ghApiGet,
  gitMinimal,
  jq,
  nix,
  writeShellApplication,
}:
writeShellApplication {
  name = "update-watchexec";
  runtimeInputs = [
    coreutils
    diffutils
    ghApiGet
    gitMinimal
    jq
    nix
  ];
  text = builtins.readFile ./update.sh;
}
