{
  coreutils,
  diffutils,
  gitMinimal,
  jq,
  libplist,
  nix,
  ripgrep,
  unzip,
  writeShellApplication,
  xmlstarlet,
}:
writeShellApplication {
  name = "update-codex-app";
  runtimeInputs = [
    coreutils
    diffutils
    gitMinimal
    jq
    libplist
    nix
    ripgrep
    unzip
    xmlstarlet
  ];
  text = builtins.readFile ./update-app.sh;
}
