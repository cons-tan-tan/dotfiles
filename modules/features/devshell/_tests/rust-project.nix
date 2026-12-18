{ mkProject }:
mkProject {
  name = "nix-mutation-test";
  root = ../_packages/nix-mutation-test;
  subject = "nixMutationTest";
}
