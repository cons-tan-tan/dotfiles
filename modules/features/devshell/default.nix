{
  perSystem =
    { inputs', pkgs, ... }:
    let
      inherit (pkgs) lib;
      nixMutationTest = pkgs.callPackage ./_packages/nix-mutation-test { };
      # Expose only the commands used by source Bats tests. Adding the full
      # packages would shadow unrelated commands on the developer's PATH.
      sourceTestTools = pkgs.linkFarm "source-test-tools" (
        lib.mapAttrs' (cmd: pkg: lib.nameValuePair "bin/${cmd}" (lib.getExe' pkg cmd)) (
          {
            node = pkgs.nodejs-slim_24;
            inherit (pkgs) perl python3 uv;
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            pgrep = pkgs.procps;
            findmnt = pkgs.util-linux;
            flock = pkgs.util-linux;
            lsfd = pkgs.util-linux;
          }
        )
      );
    in
    {
      devShells = {
        default = pkgs.mkShell {
          packages = with pkgs; [
            bats
            git
            jq
            nixMutationTest
            reuse
            shellcheck
            inputs'.tack.packages.default
            sops
            sourceTestTools
            yq-go
          ];
        };
        rust = pkgs.mkShell {
          packages = with pkgs; [
            cargo
            clippy
            git
            rustc
            rustfmt
          ];
        };
      };
    };
}
