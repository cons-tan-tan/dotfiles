{
  ciCheck,
  lib,
  pkgs,
}:
let
  package = pkgs.dotfilesPackages.gha-diag;
  closure = pkgs.closureInfo { rootPaths = [ package ]; };
  smoke = pkgs.runCommand "gha-diag-smoke" { nativeBuildInputs = [ package ]; } ''
    (
      cd ${../_packages/gha-diag/tests/fixtures}
      gha-diag valid.yaml action.yml
    )
    test -s ${package}/share/licenses/gha-diag/gha-diag-LICENSE-CC0-1.0
    test -s ${package}/share/licenses/gha-diag/actions-languageserver-LICENSE
    test -s ${package}/share/licenses/gha-diag/actions-languageserver-LICENSE-THIRD-PARTY
    test -s ${package}/share/licenses/gha-diag/actions-languageserver-third-party-licenses.json
    test -s ${package}/share/licenses/gha-diag/LICENSE-RUST-THIRD-PARTY

    if ! ${pkgs.gnugrep}/bin/grep -Eqi -- '-node(js)?-' ${closure}/store-paths; then
      echo "gha-diag runtime closure does not contain Node.js" >&2
      exit 1
    fi
    if ${pkgs.gnugrep}/bin/grep -Eqi -- '-(bun|pnpm|shellcheck|check-json(schema)?)-' ${closure}/store-paths; then
      echo "gha-diag runtime closure contains an unexpected build-time tool" >&2
      exit 1
    fi

    touch "$out"
  '';
  pythonSource = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.fileFilter (file: file.hasExt "py") ../.;
  };
  pythonTests = pkgs.runCommand "ci-python-tests" { nativeBuildInputs = [ pkgs.python3 ]; } ''
    cd ${pythonSource}
    export PYTHONPYCACHEPREFIX="$TMPDIR/pycache"
    python3 -m py_compile _scripts/*.py
    python3 -m unittest _tests/test_*.py
    touch "$out"
  '';
  shellSource = lib.fileset.toSource {
    root = ../_scripts;
    fileset = lib.fileset.fileFilter (file: file.hasExt "sh") ../_scripts;
  };
  sourceLint = pkgs.runCommand "ci-source-lint" { nativeBuildInputs = [ pkgs.shellcheck ]; } ''
    shellcheck ${shellSource}/*.sh
    touch "$out"
  '';
in
{
  owner = "CI tooling checks";
  artifacts = [
    {
      name = "gha-diag";
      path = smoke;
    }
  ];
  buildEntries = ciCheck.buildEntrySet (ciCheck.targets.linux "rust-and-bats") (
    {
      ci-source-lint = sourceLint;
    }
    // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux { ci-python-tests = pythonTests; }
  );
}
