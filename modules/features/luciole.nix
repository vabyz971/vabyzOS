# desc: Gestionnaire de fichiers Luciole (Noctalia)
# Gestionnaire de fichiers Wayland de Noctalia, aussi utilisé pour les fenêtres
# « Ouvrir / Enregistrer » des autres applications (portail FileChooser).
# Provisoire : sera remplacé par le gestionnaire de fichiers de vabyzOS.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  luciole = inputs.luciole.packages.${pkgs.stdenv.hostPlatform.system}.default;
in
{
  options.vabyz.features.luciole.enable =
    lib.mkEnableOption "Gestionnaire de fichiers Luciole (Noctalia)";

  config = lib.mkIf config.vabyz.features.luciole.enable {
    # Le paquet embarque déjà ses aides (ffmpeg, poppler, bat, 7zz, bwrap...).
    environment.systemPackages = [ luciole ];

    # Corbeille, volumes amovibles et dossiers réseau (SFTP, SMB, WebDAV)
    services.gvfs.enable = true;

    # Luciole par défaut pour ouvrir les dossiers
    xdg.mime.defaultApplications."inode/directory" = "dev.noctalia.luciole.desktop";

    # Terminal utilisé par « Ouvrir un terminal ici » (via xdg-terminal-exec)
    xdg.terminal-exec = {
      enable = true;
      settings.default = [ "com.mitchellh.ghostty.desktop" ];
    };

    # Fenêtres « Ouvrir / Enregistrer » : Luciole, avec GTK en secours.
    # Le module niri de nixpkgs choisit Nautilus (portail GNOME) par défaut.
    programs.niri.useNautilus = false;
    xdg.portal = {
      extraPortals = [ luciole ];
      config.niri."org.freedesktop.impl.portal.FileChooser" = lib.mkForce [
        "luciole"
        "gtk"
      ];
    };
  };
}
