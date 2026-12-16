# desc: Portails XDG (GTK)
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.portals.enable = lib.mkEnableOption "Portails XDG (GTK)";

  config = lib.mkIf config.vabyz.features.portals.enable {
    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      # config.common.default = [ "gtk" ];
    };
  };
}
