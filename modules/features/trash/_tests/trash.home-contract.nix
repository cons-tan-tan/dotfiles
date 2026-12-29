{ lib }:
{
  describe =
    target:
    let
      inherit (target) config pkgs;
      trashEmpty = lib.getExe' pkgs.trash-cli "trash-empty";
      activation = config.home.activation.trashDirectory;
      trashDirectory = "${config.xdg.dataHome}/Trash";
      service = config.systemd.user.services.trash-gc.Service;
      timer = config.systemd.user.timers.trash-gc;
      agent = config.launchd.agents.trash-gc;
    in
    {
      installed = builtins.elem pkgs.trash-cli config.home.packages;
      activation = lib.optionalAttrs (config.home.activation ? trashDirectory) {
        inherit (activation) after;
        executable = lib.hasSuffix "/bin/prepare-trash-directory" (lib.trim activation.data);
        directory = lib.hasInfix " TRASH_DIRECTORY=${lib.escapeShellArg trashDirectory} " activation.data;
      };
      systemdService = lib.optionalAttrs (config ? systemd.user.services.trash-gc) {
        inherit (service) Type IOSchedulingClass Nice;
        emptiesAfterSevenDays = service.ExecStart == [ "${trashEmpty} 7" ];
      };
      systemdTimer = lib.optionalAttrs (config ? systemd.user.timers.trash-gc) {
        inherit (timer.Timer) OnCalendar Persistent RandomizedDelaySec;
        inherit (timer.Install) WantedBy;
      };
      launchdAgent = lib.optionalAttrs (config ? launchd.agents.trash-gc) {
        inherit (agent) enable domain;
        inherit (agent.config) Nice ProcessType;
        emptiesAfterSevenDays =
          agent.config.ProgramArguments == [
            trashEmpty
            "7"
          ];
        schedule = map (lib.filterAttrs (_: value: value != null)) agent.config.StartCalendarInterval;
      };
    };
  expected =
    facts:
    let
      darwin = facts.environment == "darwin";
    in
    {
      installed = true;
      activation = {
        after = [ "writeBoundary" ];
        executable = true;
        directory = true;
      };
      systemdService = lib.optionalAttrs (!darwin) {
        Type = "oneshot";
        IOSchedulingClass = "idle";
        Nice = 10;
        emptiesAfterSevenDays = true;
      };
      systemdTimer = lib.optionalAttrs (!darwin) {
        OnCalendar = "*-*-* 03:00:00";
        Persistent = true;
        RandomizedDelaySec = "30min";
        WantedBy = [ "timers.target" ];
      };
      launchdAgent = lib.optionalAttrs darwin {
        enable = true;
        domain = "user";
        Nice = 10;
        ProcessType = "Background";
        emptiesAfterSevenDays = true;
        schedule = [
          {
            Hour = 3;
            Minute = 0;
          }
        ];
      };
    };
}
