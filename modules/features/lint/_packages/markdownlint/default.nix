{ pkgs }:
let
  contract = import ./contract.nix;
  mkNodeLintApp = import ../../_lib/mk-node-lint-app.nix { inherit pkgs; };
in
mkNodeLintApp {
  inherit contract;
  description = "Run markdownlint with repository-managed technical documentation modes";
  runnerText = lintExecutable: ''
    export MARKDOWNLINT_RUN_LINT="${lintExecutable}"
    export MARKDOWNLINT_RUN_CONFIG="${contract.config}"
    ${builtins.readFile ./runner.sh}
  '';
  validate = import ./validation.nix;
}
