{ pkgs }:
let
  contract = import ./contract.nix;
  mkNodeLintApp = import ../../_lib/mk-node-lint-app.nix { inherit pkgs; };
in
assert builtins.attrNames contract.modes == [ "tech-jp" ];
mkNodeLintApp {
  inherit contract;
  description = "Run textlint with repository-managed Japanese documentation lint modes";
  runnerText = lintExecutable: ''
    export TEXTLINT_RUN_LINT="${lintExecutable}"
    export TEXTLINT_RUN_TECH_JP_CONFIG="${contract.modes.tech-jp.config}"
    ${builtins.readFile ./runner.sh}
  '';
  validate = import ./validation.nix;
}
