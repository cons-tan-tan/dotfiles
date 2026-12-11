{
  flake.modules.homeManager.development-kache =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      kache =
        if lib.versionAtLeast pkgs.kache.version "2.5.1" then
          pkgs.kache
        else
          pkgs.callPackage ./_packages/kache { };
      exe = lib.getExe kache;
      shims = ".local/lib/kache/shims";
    in
    {
      key = "modules/features/development/kache/default.nix#homeManager.development-kache";

      home.packages = [ kache ];
      programs.cargo = {
        enable = true;
        package = null; # rustup supplies Cargo for the project's toolchain.
        settings.build.rustc-wrapper = exe;
        settings.profile.dev.package."*".debug = "line-tables-only";
      };

      # The Cargo shim holds the target lock even when every crate is fresh.
      home.file."${shims}/cargo".source = "${kache}/bin/kache";
      home.file."${shims}/.kache-shims".text = "";
      home.sessionPath = [ "${config.home.homeDirectory}/${shims}" ];

      xdg.configFile."kache/config.toml".source = (pkgs.formats.toml { }).generate "kache-config.toml" {
        cache = {
          auto_clean_superseded_executables = 3;
          local_max_size = "8GiB";
        };
      };

      systemd.user.services.kache = {
        Unit.Description = "Kache build cache daemon";
        Service = {
          ExecStart = "${exe} daemon run";
          Restart = "on-failure";
          RestartSec = "5s";
        };
        Install.WantedBy = [ "default.target" ];
      };
    };
}
