{ lib, ... }:
let
  userLimits = {
    MemoryHigh = "24G";
    MemoryMax = "28G";
    MemorySwapMax = "4G";
  };
in
{
  flake.modules.nixos.platform-wsl = {
    key = "modules/features/platform/wsl/memory.nix#nixos.platform-wsl";
    # Kill the pressured cgroup before the WSL VM exhausts its memory limit.
    systemd.oomd = {
      enable = true;
      enableUserSlices = true;
      settings.OOM.SwapUsedLimit = "80%";
    };
    systemd.slices."-".sliceConfig.ManagedOOMSwap = "kill";
    systemd.slices.user.sliceConfig = userLimits // {
      MemoryAccounting = true;
    };

    # WSL API processes stay under init.scope rather than user.slice.
    systemd.units."init.scope" = {
      overrideStrategy = "asDropin";
      text = ''
        [Scope]
        OOMPolicy=continue
        ManagedOOMPreference=omit
      ''
      + lib.generators.toKeyValue { } userLimits;
    };

    # Builders run below nix-daemon and need a separate service boundary.
    systemd.services.nix-daemon.serviceConfig = {
      MemoryAccounting = true;
      MemoryHigh = "20G";
      MemoryMax = "24G";
      MemorySwapMax = "4G";
    };
  };
}
