{
  lib,
  publicApps,
  subjects,
}:
{
  group = "rustCli";
  nativeBuildInputs = [ subjects.applySecretsCore ];
  environment = {
    APPLY_SECRETS_PUBLIC_BIN = publicApps.apply-secrets.program;
    APPLY_SECRETS_TEST_BIN = lib.getExe subjects.applySecretsCore;
  };
  testFiles = [ "modules/features/security/secrets/_tests/apply-secrets.bats" ];
}
