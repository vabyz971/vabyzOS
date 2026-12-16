# desc: Compositeur Wayland Hyprland (flottant + tuiles)
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.hyprland.enable = lib.mkEnableOption "Compositeur Wayland Hyprland";

  # Socle minimal : la config utilisateur (raccourcis, flou, règles) arrive avec le shell vabyz.
  config = lib.mkIf config.vabyz.features.hyprland.enable {
    programs.hyprland = {
      enable = true;
      withUWSM = true;
      xwayland.enable = true;
    };

    environment.systemPackages = with pkgs; [
      gpu-screen-recorder
    ];
  };
}
