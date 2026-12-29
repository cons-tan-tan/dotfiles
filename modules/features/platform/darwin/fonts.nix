_: {
  flake.modules.darwin.platform-darwin = { pkgs, ... }: {
    key = __curPos.file + "#darwin.platform-darwin";

    fonts.packages = with pkgs; [
      hackgen-nf-font
      nerd-fonts.symbols-only
    ];
  };
}
