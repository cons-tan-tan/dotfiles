{ lib, pkgs }:
let
  mvFixture = pkgs.writeShellApplication {
    name = "windows-companion-deploy-mv-fixture";
    text = ''
      if [[ ''${WINDOWS_COMPANION_DEPLOY_MV_FAIL:-} == 1 ]]; then
        exit 71
      fi
      exec ${pkgs.coreutils}/bin/mv "$@"
    '';
  };
  rsyncFixture = pkgs.writeShellApplication {
    name = "windows-companion-deploy-rsync-fixture";
    text = ''
      if [[ $1 == --dry-run ]]; then
        exec ${pkgs.rsync}/bin/rsync "$@"
      fi

      : "''${WINDOWS_COMPANION_DEPLOY_RSYNC_STATE:?}"
      count=0
      if [[ -e $WINDOWS_COMPANION_DEPLOY_RSYNC_STATE ]]; then
        read -r count <"$WINDOWS_COMPANION_DEPLOY_RSYNC_STATE"
      fi
      count=$((count + 1))
      printf '%s\n' "$count" >"$WINDOWS_COMPANION_DEPLOY_RSYNC_STATE"

      if [[ ''${WINDOWS_COMPANION_DEPLOY_RSYNC_FAIL_AT:-} == "$count" ]]; then
        exit 72
      fi

      ${pkgs.rsync}/bin/rsync "$@"

      if [[ ''${WINDOWS_COMPANION_DEPLOY_RSYNC_SIGNAL_AFTER_AT:-} == "$count" ]]; then
        kill -TERM "$PPID"
        exit 143
      fi
    '';
  };
  testPackage = pkgs.callPackage ../_packages/companion-deploy {
    mvBin = lib.getExe mvFixture;
    # The fixture receives a writable sandbox path from Bats at runtime.
    rootPrefix = null;
    rsyncBin = lib.getExe rsyncFixture;
  };
in
{
  group = "shellWrappers";
  nativeBuildInputs = [ pkgs.jq ];
  environment = {
    WINDOWS_COMPANION_DEPLOY_TEST_BIN = lib.getExe testPackage;
  };
  testFiles = [ "modules/features/windows/_tests/windows-companion-deploy.bats" ];
}
