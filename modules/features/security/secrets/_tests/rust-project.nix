{ mkProject }:
mkProject {
  name = "apply-secrets";
  root = ../_packages/apply-secrets;
  subject = "applySecretsCore";
}
