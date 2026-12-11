{
  darwin,
  integratedWsl,
  standaloneLinux,
  standaloneWsl,
}:
let
  scheduled =
    home:
    home.systemd.user.services ? dev-cache-gc
    && home.systemd.user.timers ? dev-cache-gc
    && builtins.elem "timers.target" home.systemd.user.timers.dev-cache-gc.Install.WantedBy;
in
{
  actual = {
    integrated = scheduled integratedWsl;
    standalone = scheduled standaloneWsl;
    linux = scheduled standaloneLinux;
    mac = scheduled darwin;
    inherit (integratedWsl.systemd.user.timers.dev-cache-gc.Timer) OnCalendar Persistent;
  };
  expected = {
    integrated = true;
    standalone = true;
    linux = false;
    mac = false;
    OnCalendar = "weekly";
    Persistent = true;
  };
}
