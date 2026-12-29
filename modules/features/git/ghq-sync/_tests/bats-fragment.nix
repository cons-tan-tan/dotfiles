{
  group = "shellWrappers";
  testFiles = [ ./ghq-fetch-all.bats ];
  sourceFiles = [
    ../_packages/fetch-all/ghq-fetch-all.sh
  ];
}
