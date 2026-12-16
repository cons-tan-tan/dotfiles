{
  darwin,
  darwinResult,
  darwinSystem,
  username,
}:
let
  colima = darwin.services.colima.profiles.default.settings;
in
{
  actual = {
    colimaHasDataDisk = (colima.disk or 0) > 0;
    colimaMounts = colima.mounts or null;
    colimaAtLogin = darwin.launchd.agents.colima-default.config.RunAtLoad or false;
    dockerContext = darwin.programs.docker-cli.settings.currentContext or null;
    sleepctlArguments = darwinSystem.launchd.daemons.sleepctld.serviceConfig.ProgramArguments;
    sleepctlLifecycle = {
      inherit (darwinSystem.launchd.daemons.sleepctld.serviceConfig)
        KeepAlive
        ProcessType
        RunAtLoad
        ThrottleInterval
        ;
      userName = darwinSystem.launchd.daemons.sleepctld.serviceConfig.UserName or null;
    };
  };
  expected = {
    colimaHasDataDisk = true;
    colimaMounts = [ ];
    colimaAtLogin = true;
    dockerContext = "colima";
    sleepctlArguments = [
      "${darwinResult.pkgs.dotfilesPackages.sleepctl}/bin/sleepctld"
      "--allowed-user"
      username
    ];
    sleepctlLifecycle = {
      KeepAlive = true;
      ProcessType = "Background";
      RunAtLoad = true;
      ThrottleInterval = 5;
      userName = null;
    };
  };
}
