# desc: Gestionnaire de fichiers Nautilus
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.nautilus.enable = lib.mkEnableOption "Gestionnaire de fichiers Nautilus";

  config = lib.mkIf config.vabyz.features.nautilus.enable {
    environment.systemPackages = with pkgs; [
      nautilus
      nautilus-python
      image-roll
      nwg-look
      glib
      gsettings-desktop-schemas
    ];
    programs.nautilus-open-any-terminal = {
      enable = true;
      terminal = "ghostty";
    };

    services.gnome.sushi.enable = true; # Prévisualisation des miniatures
    services.gvfs.enable = true; # Trash, volumes réseaux
    services.tumbler.enable = true;
    services.gnome.gnome-keyring.enable = true; # Support pour Nautilus et trousseau de clés (et autres apps GTK/Gnome)
  };
}
