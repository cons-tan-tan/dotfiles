{
  group = "shellWrappers";
  testFiles = [
    "modules/features/apps/host/_tests/apply-winget.bats"
    "modules/features/apps/host/_tests/linux-host-apps.bats"
    "modules/features/apps/host/_tests/public-host-apps.bats"
  ];
  sourceFiles = [
    "modules/features/apps/host/_scripts/apply-winget.sh"
    "modules/features/apps/host/_scripts/linux-host.sh"
  ];
}
