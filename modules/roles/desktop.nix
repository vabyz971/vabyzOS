# Rôle desktop : poste graphique (PC fixe, portables, VM de bureau).
{ config, lib, ... }:
let
  inherit (lib) mkDefault;
  cfg = config.vabyz;
  isLaptop = lib.elem "laptop" cfg.roles;
in
{
  options.vabyz.desktop.compositor = lib.mkOption {
    type = lib.types.enum [
      "niri"
      "hyprland"
    ];
    # niri reste le défaut tant que le shell vabyz n'est pas prêt (jalon 4) :
    # la config Hyprland côté utilisateur (raccourcis, règles) reste à écrire.
    default = "niri";
    description = "Compositeur Wayland du rôle desktop.";
  };

  config = lib.mkIf (lib.elem "desktop" cfg.roles) {
    vabyz.features = {
      fonts.enable = mkDefault true;
      gnome-app.enable = mkDefault true;
      pkgs-store.enable = mkDefault true;
      zen-browser.enable = mkDefault true;
      noctalia.enable = mkDefault true;
      noctalia-greeter.enable = mkDefault true;
      niri.enable = mkDefault (cfg.desktop.compositor == "niri");
      hyprland.enable = mkDefault (cfg.desktop.compositor == "hyprland");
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
