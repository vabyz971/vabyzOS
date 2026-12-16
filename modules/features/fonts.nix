# desc: Polices (Nerd Fonts, emoji, CJK)
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.fonts.enable = lib.mkEnableOption "Polices (Nerd Fonts, emoji, CJK)";

  config = lib.mkIf config.vabyz.features.fonts.enable {
    fonts = {
      packages = with pkgs; [
        nerd-fonts.jetbrains-mono
        noto-fonts-color-emoji
        noto-fonts-cjk-sans
        font-awesome
        symbola
        material-icons
        fira-code
        fira-code-symbols
      ];
    };
  };
}
