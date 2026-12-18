{
  lib,
  publicApps,
  rustChecks,
}:
{
  group = "rustCli";
  environment = {
    APPLY_SECRETS_PUBLIC_BIN = publicApps.apply-secrets.program;
    APPLY_SECRETS_TEST_BIN = lib.getExe rustChecks.apply-secrets-rust;
  };
  testFiles = [ "modules/features/security/secrets/_tests/apply-secrets.bats" ];
}
