{
  ciCheck,
  inputs,
  lib,
  moduleSuiteFiles,
  pkgs,
  repoRoot,
}:
let
  protocol = import ./module-suite-protocol.nix { inherit lib; };
  loadEntry =
    path:
    let
      fixture = import path {
        caseName = null;
        inherit inputs lib repoRoot;
      };
      validation = protocol.validateFixture path fixture;
    in
    builtins.seq validation { inherit fixture path; };

  mkCheck =
    entry:
    let
      inherit (entry) fixture path;
      inherit (fixture.meta) checkName execution hestiaGroup;
      positiveResult = lib.debug.throwTestFailures {
        failures = lib.debug.runTests fixture.tests;
      };
      failureCaseNames = builtins.attrNames fixture.failureCases;
      suiteRelativePath = lib.removePrefix "${toString repoRoot}/" (toString path);
      failureRunner = builtins.toFile "module-suite-failure-case.nix" ''
        { caseName }:
        let
          lib = import (${inputs.nixpkgs.outPath} + "/lib");
          pkgs = import ${inputs.nixpkgs.outPath} { system = "x86_64-linux"; };
          nixosSystem = args: import (${inputs.nixpkgs.outPath} + "/nixos/lib/eval-config.nix") (
            {
              inherit lib;
              system = null;
            }
            // args
          );
          inputs = {
            flake-parts.flakeModules.modules = ${inputs.flake-parts.outPath} + "/extras/modules.nix";
            home-manager.lib = import (${inputs.home-manager.outPath} + "/lib") { inherit lib; };
            nixpkgs = {
              lib = lib // { inherit nixosSystem; };
              legacyPackages.x86_64-linux = pkgs;
            };
          };
        in
        import ${repoRoot}/${suiteRelativePath} {
          inherit caseName inputs lib;
          repoRoot = ${repoRoot};
        }
      '';
      runFailureCases = lib.concatMapStringsSep "\n" (
        name:
        let
          checkExpectedFragments = lib.concatMapStringsSep "\n" (expectedFragment: ''
            if ! rg --fixed-strings --quiet -- ${lib.escapeShellArg expectedFragment} "$TMPDIR/${name}.diagnostic"; then
              printf 'unexpected Module suite diagnostic: %s\n' ${lib.escapeShellArg name} >&2
              printf 'expected fragment: %s\n' ${lib.escapeShellArg expectedFragment} >&2
              head -c 4096 "$TMPDIR/${name}.diagnostic" >&2
              printf '\n' >&2
              exit 1
            fi
          '') fixture.failureCases.${name}.expectedFragments;
        in
        ''
          if nix-instantiate \
            --log-format internal-json \
            --eval \
            --strict \
            ${failureRunner} \
            --argstr caseName ${lib.escapeShellArg name} \
            >"$TMPDIR/${name}.stdout" \
            2>"$TMPDIR/${name}.stderr"; then
            printf 'expected Module suite fixture to fail: %s\n' ${lib.escapeShellArg name} >&2
            exit 1
          fi

          if ! jq --raw-input --raw-output --slurp -f ${./root-diagnostic.jq} "$TMPDIR/${name}.stderr" >"$TMPDIR/${name}.diagnostic"; then
            printf 'could not extract root Module suite diagnostic: %s\n' ${lib.escapeShellArg name} >&2
            head -c 4096 "$TMPDIR/${name}.stderr" >&2
            printf '\n' >&2
            exit 1
          fi

          ${checkExpectedFragments}
        ''
      ) failureCaseNames;
      check = builtins.seq positiveResult (
        pkgs.runCommand checkName
          {
            nativeBuildInputs = [
              pkgs.jq
              pkgs.nix
              pkgs.ripgrep
            ];
          }
          ''
            set -euo pipefail
            export NIX_STATE_DIR="$TMPDIR/nix-state"
            export XDG_CACHE_HOME="$TMPDIR/xdg-cache"
            mkdir -p "$NIX_STATE_DIR/profiles/per-user" "$XDG_CACHE_HOME"
            ${runFailureCases}
            touch "$out"
          ''
      );
    in
    {
      name = checkName;
      inherit execution;
      value = check;
      buildEntry = ciCheck.buildEntry (ciCheck.targets.linux hestiaGroup) check;
    };

  entries = map loadEntry moduleSuiteFiles;
  identitiesValid = protocol.validateSuiteIdentities entries;
  checks = map mkCheck entries;
  evaluationCompleteChecks = lib.listToAttrs (
    map (check: {
      inherit (check) name value;
    }) (builtins.filter (check: check.execution == "evaluation-complete") checks)
  );
  buildEntries = lib.listToAttrs (
    map (check: {
      inherit (check) name;
      value = check.buildEntry;
    }) (builtins.filter (check: check.execution == "build") checks)
  );
in
builtins.seq identitiesValid { inherit buildEntries evaluationCompleteChecks; }
