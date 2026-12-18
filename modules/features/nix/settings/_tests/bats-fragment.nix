{
  lib,
  publicApps,
  rustChecks,
}:
{
  group = "rustCli";
  nativeBuildInputs = [ rustChecks.apply-nix-settings-rust ];
  environment = {
    APPLY_NIX_SETTINGS_PUBLIC_BIN = publicApps.apply-nix-settings.program;
    APPLY_NIX_SETTINGS_TEST_BIN = lib.getExe rustChecks.apply-nix-settings-rust;
  };
  testFiles = [ "modules/features/nix/settings/_tests/apply-nix-settings.bats" ];
}
