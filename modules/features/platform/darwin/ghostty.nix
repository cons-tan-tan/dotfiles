_: {
  flake.modules.homeManager.platform-ghostty = { pkgs, ... }: {
    key = __curPos.file + "#homeManager.platform-ghostty";

    programs.ghostty = {
      enable = true;
      package = pkgs.ghostty-bin;
      settings = {
        background-opacity = 0.7;
        font-family = [
          "HackGen Console NF"
          "Symbols Nerd Font Mono"
        ];
      };
    };
  };
}
