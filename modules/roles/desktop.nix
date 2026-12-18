# Rôle desktop : poste graphique (PC fixe, portables, VM de bureau).
{ config, lib, ... }:
let
  inherit (lib) mkDefault;
  cfg = config.vabyz;
  isLaptop = lib.elem "laptop" cfg.roles;
in
{
  config = lib.mkIf (lib.elem "desktop" cfg.roles) {
    vabyz.features = {
      fonts.enable = mkDefault true;
      gnome-app.enable = mkDefault true;
      pkgs-store.enable = mkDefault true;
      zen-browser.enable = mkDefault true;
      noctalia.enable = mkDefault true;
      noctalia-greeter.enable = mkDefault true;
      niri.enable = mkDefault true;
      # Gestionnaire de fichiers (provisoire, en attendant celui de vabyzOS)
      luciole.enable = mkDefault true;
      # Portails XDG : partage d'écran, sélecteur de fichiers
      portals.enable = mkDefault true;
      # Synchronisation des dossiers dès que la machine est dans le VPN du parc
      syncthing.enable = mkDefault cfg.features.vpn.enable;
    };

    # Bluetooth
    hardware.bluetooth.enable = true;
    services.blueman.enable = true;

    # Énergie (sur portable, noctalia fournit son propre service de profils)
    services.upower.enable = true;
    services.power-profiles-daemon.enable = !isLaptop;

    # Son : PipeWire
    security.rtkit.enable = true;
    services.pulseaudio.enable = false;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      # If you want to use JACK applications, uncomment this
      #jack.enable = true;
    };
  };
}
