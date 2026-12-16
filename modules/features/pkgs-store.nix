# desc: Flatpak + GNOME Logiciels
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features."pkgs-store".enable = lib.mkEnableOption "Flatpak + GNOME Logiciels";

  config = lib.mkIf config.vabyz.features."pkgs-store".enable {
    services = {
      flatpak.enable = true;
    };
    environment.systemPackages = with pkgs; [
      flatpak-xdg-utils
      gnome-software
    ];
  };
}
