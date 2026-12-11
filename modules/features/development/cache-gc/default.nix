{
  flake.modules.homeManager.development-cache-gc =
    { lib, pkgs, ... }:
    let
      path = lib.makeBinPath [
        pkgs.coreutils
        pkgs.procps
        pkgs.util-linux
        pkgs.uv
      ];
    in
    {
      key = "modules/features/development/cache-gc/default.nix#homeManager.development-cache-gc";

      systemd.user.services.dev-cache-gc = {
        Unit.Description = "Prune old npm temporary files and unused uv cache entries";
        Service = {
          Type = "oneshot";
          Environment = "PATH=${path}";
          ExecStart =
            "${lib.getExe pkgs.uv} run --no-project --no-config --no-cache --offline"
            + " --python ${pkgs.python3.interpreter} ${./_scripts/dev-cache-gc.py}";
          Nice = 10;
          IOSchedulingClass = "idle";
        };
      };
      systemd.user.timers.dev-cache-gc = {
        Unit.Description = "Weekly development cache cleanup";
        Timer = {
          OnCalendar = "weekly";
          Persistent = true;
          RandomizedDelaySec = "30min";
        };
        Install.WantedBy = [ "timers.target" ];
      };
    };
}
