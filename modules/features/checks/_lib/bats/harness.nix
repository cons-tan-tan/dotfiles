{
  lib,
  pkgs,
  repoRoot,
}:
{
  environment ? { },
  name,
  nativeBuildInputs,
  sourceFiles,
  testFiles,
}:
let
  shardSource = lib.fileset.toSource {
    root = repoRoot;
    fileset = lib.fileset.unions (testFiles ++ sourceFiles);
  };
  relative = path: lib.removePrefix "./" (lib.path.removePrefix repoRoot path);
  metadata.testFiles = map relative testFiles;
  requiredFiles = metadata.testFiles ++ map relative sourceFiles;
  requiredEnvironment = builtins.attrNames environment;
in
{
  inherit (metadata) testFiles;
  check =
    pkgs.runCommand name
      (
        {
          nativeBuildInputs = [
            pkgs.bash
            pkgs.bats
          ]
          ++ nativeBuildInputs;
          passthru = metadata;
        }
        // environment
      )
      ''
        cp -R ${shardSource} repo
        chmod -R u+w repo
        cd repo
        export DOTFILES_TEST_REPO_ROOT=$PWD
        export DOTFILES_TEST_REQUIRE_FIXTURES=1

        for required in ${lib.escapeShellArgs requiredFiles}; do
          if [[ ! -e "$required" ]]; then
            echo "${name}: required shard source is missing: $required" >&2
            exit 1
          fi
        done

        ${lib.optionalString (requiredEnvironment != [ ]) ''
          for variable in ${lib.escapeShellArgs requiredEnvironment}; do
            if [[ -z "$(printenv "$variable")" ]]; then
              echo "${name}: required test environment is missing: $variable" >&2
              exit 1
            fi
          done
        ''}

        bats --print-output-on-failure ${lib.escapeShellArgs metadata.testFiles}
        touch "$out"
      '';
}
