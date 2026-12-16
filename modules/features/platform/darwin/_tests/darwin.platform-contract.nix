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
    colimaOnDemand = darwin.services.colima.enable && !(darwin.launchd.agents ? colima-default);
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
    colimaOnDemand = true;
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
