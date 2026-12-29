{ pkgs }:
let
  agentPackageSources = import ../../base/_interface/package-sources.nix;
  codexFixture = pkgs.writeShellApplication {
    name = "codex";
    text = ''
      : "''${TEST_TMPDIR:?}"
      printf 'arg:%s\n' "$@" >"$TEST_TMPDIR/result"
    '';
  };
  testPackage = pkgs.callPackage ../_packages/codex/wrapped-package.nix {
    codex = codexFixture;
  };
  updateApp = pkgs.callPackage ../_scripts/update-app.nix {
    unzip = pkgs.writeShellApplication {
      name = "unzip";
      text = ''
        ${pkgs.lib.getExe' pkgs.unzip "unzip"} "$@"
        if [[ ''${1-} == -Z1 && ''${CODEX_TEST_FAIL_ZIP_LISTING:-} == 1 ]]; then
          exit 9
        fi
      '';
    };
    nix = pkgs.writeShellApplication {
      name = "nix";
      runtimeInputs = [ pkgs.jq ];
      text = ''
        if [[ ''${!#} == https://example.invalid/appcast.xml ]]; then
          jq -n --arg storePath "$UPDATE_APPCAST" '{storePath: $storePath}'
        else
          jq -n --arg storePath "$UPDATE_ARCHIVE" \
            '{storePath: $storePath, hash: "sha256-new"}'
        fi
      '';
    };
  };
  hooksConfig = pkgs.callPackage ../_packages/hooks-config.nix {
    agentConfigHelper = pkgs.callPackage agentPackageSources.configHelper { };
    taplo = pkgs.writeShellApplication {
      name = "taplo";
      text = ''
        ${pkgs.lib.getExe' pkgs.taplo "taplo"} "$@"
        if [[ ''${2-} == --schema && -n ''${CODEX_HOOKS_TEST_SAVE_TARGET:-} ]]; then
          [[ $CODEX_HOOKS_TEST_SAVE_TARGET == "''${BATS_TEST_TMPDIR:?}/"* ]]
          printf 'preserved = "saved during validation"\n' >"$CODEX_HOOKS_TEST_SAVE_TARGET"
        fi
      '';
    };
    codex = pkgs.writeShellApplication {
      name = "codex";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.jq
      ];
      text = builtins.readFile ./hooks-app-server.sh;
    };
    hooksJsonPath = "/fixture/.codex/hooks.json";
    hooksJson = pkgs.writeText "test-codex-hooks.json" (
      builtins.toJSON {
        hooks.SessionStart = [
          {
            hooks = [
              {
                type = "command";
                command = "fixture-command";
                timeout = 10;
              }
            ];
          }
        ];
      }
    );
    managedHookManifest = pkgs.writeText "test-codex-hook-manifest.json" (
      builtins.toJSON [
        {
          eventName = "sessionStart";
          handlerType = "command";
          matcher = null;
          command = "fixture-command";
          timeoutSec = 10;
        }
      ]
    );
    baseMergePayloadJson = pkgs.writeText "test-codex-config-merge.json" ''
      {"model": "managed"}
    '';
    codexSchema = pkgs.writeText "test-codex-config-schema.json" (
      builtins.toJSON {
        type = "object";
        properties.preserved.type = "string";
      }
    );
  };
in
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.git
    pkgs.jq
    pkgs.ripgrep
    pkgs.zip
  ];
  environment = {
    CODEX_UPDATE_TEST_BIN = pkgs.lib.getExe updateApp;
    CODEX_WRAPPER_TEST_PACKAGE = testPackage;
    CODEX_CONFIG_RECONCILE_TEST_PACKAGE = hooksConfig.reconcile;
    CODEX_HOOK_STATE_TEST_GENERATOR = hooksConfig.generateState;
    CODEX_HOOK_STATE_TEST_PAYLOAD = hooksConfig.mergePayload;
  };
  testFiles = [
    "modules/features/agents/codex/_tests/codex-wrapper.bats"
    "modules/features/agents/codex/_tests/update-app.bats"
    "modules/features/agents/codex/_tests/hooks-config.bats"
  ];
  sourceFiles = [
    "modules/features/agents/codex/_packages/codex/codex-wrapper.sh"
  ];
}
