{
  group = "shellWrappers";
  fixture = {
    nativeBuildInputs = [ ];
    environment = { };
  };
  shard = {
    testFiles = [ "modules/features/platform/wsl/_tests/wsl-compact.bats" ];
    sourceFiles = [ "modules/features/platform/wsl/_scripts/wsl-compact.sh" ];
  };
}
