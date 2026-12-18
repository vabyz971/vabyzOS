# Réglages propres à « server » (rôles et fonctionnalités sont choisis dans settings.nix)
{ ... }:
{
  # Disque : SSD SATA Micron 256 Go, effacé et partitionné par disko à l'installation
  # (nixos-anywhere). Identifiant stable : ne dépend pas de l'ordre sda/sdb.
  disko.devices.disk.main = {
    device = "/dev/disk/by-id/ata-MTFDDAK256TBN-1AR1ZABHA_UFZMN01J772CNR";
    type = "disk";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          type = "EF00";
          size = "1G";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };

  # Mémoire compressée en guise de swap (8 Go de RAM)
  zramSwap.enable = true;
}
