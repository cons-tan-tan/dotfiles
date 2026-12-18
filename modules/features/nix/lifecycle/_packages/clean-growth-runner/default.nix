{
  checker,
  cleanupArguments ? [ ],
  cleanupCommand,
  coreutils,
  growthPolicy ? (import ../../_data/cleanup-policy.nix).growth,
  lib,
  storePath ? "/nix/store",
  writeShellApplication,
}:
writeShellApplication {
  name = "nh-clean-growth-runner";
  runtimeInputs = [ coreutils ];

  text = ''
    readonly growth_checker=${lib.escapeShellArg (lib.getExe checker)}
    readonly cleanup_command=(${lib.escapeShellArgs ([ cleanupCommand ] ++ cleanupArguments)})
    readonly query_timeout=${lib.escapeShellArg growthPolicy.queryTimeout}
    readonly maximum_age_seconds=${lib.escapeShellArg (toString growthPolicy.maximumAgeSeconds)}
    readonly retry_interval_seconds=${lib.escapeShellArg (toString growthPolicy.retryIntervalSeconds)}
    readonly store_path=${lib.escapeShellArg storePath}
    readonly threshold_bytes=${lib.escapeShellArg (toString growthPolicy.thresholdBytes)}

    ${builtins.readFile ./nh-clean-growth-runner.sh}
  '';
}
