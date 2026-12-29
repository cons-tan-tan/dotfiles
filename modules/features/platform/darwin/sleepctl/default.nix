_: {
  flake.modules.darwin.platform-sleepctl =
    { config, pkgs, ... }:
    {
      key = __curPos.file + "#darwin.platform-sleepctl";

      launchd.daemons.sleepctld.serviceConfig = {
        ProgramArguments = [
          "${pkgs.dotfilesPackages.sleepctl}/bin/sleepctld"
          "--allowed-user"
          config.system.primaryUser
        ];
        RunAtLoad = true;
        KeepAlive = true;
        ProcessType = "Background";
        ThrottleInterval = 5;
        StandardOutPath = "/var/log/sleepctld.log";
        StandardErrorPath = "/var/log/sleepctld.err.log";
      };
    };

  flake.modules.homeManager.platform-sleepctl = { pkgs, ... }: {
    key = __curPos.file + "#homeManager.platform-sleepctl";

    home.packages = [ pkgs.dotfilesPackages.sleepctl ];
  };
}
