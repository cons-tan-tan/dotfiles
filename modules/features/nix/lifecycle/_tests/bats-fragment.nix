{
  lib,
  pkgs,
  username,
}:
let
  nhWithDefaults = pkgs.callPackage ../_packages/nh {
    osFlake = ".#wsl";
    homeFlake = ".#user@linux";
    darwinFlake = ".#mac";
  };
  cleanupSystemd =
    if pkgs.stdenv.hostPlatform.isLinux then
      pkgs.callPackage ../_packages/cleanup-systemd {
        enableTestOverrides = true;
        homedir = "/home/${username}";
        inherit username;
        nh = pkgs.nh;
        nix = pkgs.nix;
      }
    else
      null;
  resultRootPruner = pkgs.callPackage ../_packages/result-root-pruner { };
  storeGrowthChecker = pkgs.callPackage ../_packages/store-growth-checker { };
  growthCheckerProbe = pkgs.writeShellApplication {
    name = "nix-store-growth-checker";
    text = ''
      printf '%s\n' "$@" >>"$GROWTH_CHECKER_ARGS"
      if [[ $1 == record ]]; then
        exit "''${GROWTH_RECORD_STATUS:-0}"
      fi
      exit "''${GROWTH_CHECKER_STATUS:-0}"
    '';
  };
  growthCleanupProbe = pkgs.writeShellApplication {
    name = "growth-cleanup-probe";
    text = ''
      printf '%s\n' "$@" >"$GROWTH_CLEANUP_ARGS"
      exit "''${GROWTH_CLEANUP_STATUS:-0}"
    '';
  };
  cleanGrowthRunnerContract = pkgs.callPackage ../_packages/clean-growth-runner {
    checker = growthCheckerProbe;
    cleanupCommand = lib.getExe growthCleanupProbe;
    cleanupArguments = [
      "--user"
      "start"
      "nh-clean.service"
    ];
    queryTimeout = "2s";
    maximumAgeSeconds = 789;
    retryIntervalSeconds = 456;
    storePath = "/test/store";
    thresholdBytes = 123;
  };
  cleanGrowthTimeoutRunnerContract = pkgs.callPackage ../_packages/clean-growth-runner {
    checker = storeGrowthChecker;
    cleanupCommand = lib.getExe growthCleanupProbe;
    queryTimeout = "1s";
    maximumAgeSeconds = 789;
    retryIntervalSeconds = 456;
    storePath = "/tmp/nh-clean-growth-runner-timeout-store";
    thresholdBytes = 123;
  };
in
{
  group = "shellWrappers";
  fixture = {
    nativeBuildInputs = [
      cleanGrowthRunnerContract
      cleanGrowthTimeoutRunnerContract
      resultRootPruner
      storeGrowthChecker
    ];
    environment = {
      NH_CLEAN_GROWTH_RUNNER_BIN = lib.getExe cleanGrowthRunnerContract;
      NH_CLEAN_GROWTH_TIMEOUT_RUNNER_BIN = lib.getExe cleanGrowthTimeoutRunnerContract;
      NH_CLEANUP_SYSTEMD_PACKAGE = lib.optionalString pkgs.stdenv.hostPlatform.isLinux cleanupSystemd;
      NH_DEFAULTS_BIN = lib.getExe nhWithDefaults;
      NH_RESULT_ROOT_PRUNER_BIN = lib.getExe resultRootPruner;
      NIX_STORE_GROWTH_CHECKER_BIN = lib.getExe storeGrowthChecker;
    };
    requiredEnvironment = [
      "NH_CLEAN_GROWTH_RUNNER_BIN"
      "NH_CLEAN_GROWTH_TIMEOUT_RUNNER_BIN"
      "NH_DEFAULTS_BIN"
      "NH_RESULT_ROOT_PRUNER_BIN"
      "NIX_STORE_GROWTH_CHECKER_BIN"
    ]
    ++ lib.optional pkgs.stdenv.hostPlatform.isLinux "NH_CLEANUP_SYSTEMD_PACKAGE";
  };
  shard = {
    testFiles = [
      "modules/features/nix/lifecycle/_tests/nh-clean-growth-runner.bats"
      "modules/features/nix/lifecycle/_tests/nh-cleanup-systemd.bats"
      "modules/features/nix/lifecycle/_tests/nh-defaults.bats"
      "modules/features/nix/lifecycle/_tests/nh-result-root-pruner.bats"
      "modules/features/nix/lifecycle/_tests/nix-store-growth-checker.bats"
    ];
    sourceFiles = [
      "modules/features/nix/lifecycle/_packages/cleanup-systemd/install-nh-cleanup-systemd.sh"
      "modules/features/nix/lifecycle/_packages/clean-growth-runner/nh-clean-growth-runner.sh"
      "modules/features/nix/lifecycle/_packages/result-root-pruner/nh-prune-result-roots.sh"
      "modules/features/nix/lifecycle/_packages/store-growth-checker/nix-store-growth-checker.sh"
    ];
  };
}
