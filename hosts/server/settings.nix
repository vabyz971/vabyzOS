# Réglages de la machine « server » (homelab, Intel, allumé en permanence) — généré par install.sh, modifiable à la main.
# Valeurs par défaut et description des champs : lib/default.nix (defaultSettings).
{
  hostName = "server-vabyz";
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
    "server"
    "homelab"
  ];

  # Disque effacé et partitionné par disko à l'installation (modules/core/disk.nix) :
  # SSD SATA Micron 256 Go. Identifiant stable : ne dépend pas de l'ordre sda/sdb.
  disk = "/dev/disk/by-id/ata-MTFDDAK256TBN-1AR1ZABHA_UFZMN01J772CNR";
  encryptDisk = false;

  # Matériel (modules/hardware/)
  cpu = "intel";
  gpu = "none";

  # Fonctionnalités en plus de celles des rôles (modules/features/)
  # Le rôle server active déjà ssh.
  features = [ ];

  # Modules home-manager de home/optional/
  homeModules = [ ];
}
