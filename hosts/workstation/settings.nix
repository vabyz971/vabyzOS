# Réglages de la machine « workstation » (Poste principal (PC fixe)) — généré par install.sh, modifiable à la main.
# Valeurs par défaut et description des champs : lib/default.nix (defaultSettings).
{
  hostName = "workstation-vabyz";
  username = "vabyz971";
  gitUsername = "vabyz971";
  gitEmail = "vabyz971@gmail.com";

  locale = "fr_FR.UTF-8";
  timezone = "America/Toronto";
  keyboardLayout = "fr,us";
  keyboardOptions = "grp:alt_shift_toggle";

  passwordMode = "sops";

  # Rôles (modules/roles/) : desktop, laptop, server, homelab
  roles = [
    "desktop"
  ];

  # Matériel (modules/hardware/)
  cpu = "amd";
  gpu = "nvidia";

  # Fonctionnalités en plus de celles des rôles (modules/features/)
  features = [
    "zen-kernel"
    "appimage"
    "vivaldi"
    "development"
    "docker"
    "game"
    "nautilus"
    "qemu"
    "openrgb"
    "blip"
  ];

  # Modules home-manager de home/optional/
  homeModules = [
    "niri"
    "noctalia"
    "nautilus"
    "virtmanager"
  ];
}
