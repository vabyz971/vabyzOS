# Réglages de la machine « chromebook » (portable 2, Chromebook Intel) — généré par install.sh, modifiable à la main.
# Valeurs par défaut et description des champs : lib/default.nix (defaultSettings).
{
  hostName = "chromebook-vabyz";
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
    "laptop"
  ];

  # Disque effacé et partitionné par disko à l'installation (modules/core/disk.nix) :
  # eMMC 32 Go. Identifiant fixe : /dev/mmcblkN peut changer quand la carte SD est détectée.
  disk = "/dev/disk/by-id/mmc-DA4032_0x0d213243";
  encryptDisk = false;

  # Matériel (modules/hardware/)
  cpu = "intel";
  gpu = "intel";

  # Fonctionnalités en plus de celles des rôles (modules/features/)
  features = [
    "ssh"
    "vpn"
  ];

  # Modules home-manager de home/optional/
  homeModules = [
    "niri"
    "noctalia"
    "xdg-dirs"
  ];
}
