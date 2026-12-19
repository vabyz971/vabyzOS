# Partitionnement standard d'une machine installée par install.sh (nixos-anywhere + disko).
# Rempli depuis settings.nix (disk, encryptDisk). Une machine peut aussi définir son propre
# disko.devices dans hosts/<nom>/default.nix et laisser vabyz.disk.device à null.
#
#   ESP  1 Go, vfat, /boot (umask 0077 : la graine aléatoire du chargeur reste privée)
#   root le reste, ext4, /    — dans un conteneur LUKS si encrypt = true
{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz.disk;

  rootFs = {
    type = "filesystem";
    format = "ext4";
    mountpoint = "/";
  };
in
{
  options.vabyz.disk = {
    device = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "/dev/disk/by-id/nvme-Samsung_SSD_980_1TB_S64ANS0T000000X";
      description = ''
        Disque d'installation (de préférence /dev/disk/by-id/…, qui ne change pas d'un
        démarrage à l'autre). null : la machine gère son partitionnement elle-même.
        Attention : nixos-anywhere efface entièrement ce disque.
      '';
    };
    encrypt = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Chiffre la partition racine (LUKS). La phrase de passe est demandée à chaque
        démarrage : à éviter sur un serveur qui doit redémarrer seul.
      '';
    };
    passwordFile = mkOption {
      type = types.str;
      default = "/tmp/vabyz-disk.key";
      description = ''
        Fichier lu uniquement pendant l'installation pour créer le conteneur LUKS
        (fourni par nixos-anywhere --disk-encryption-keys). Jamais copié sur la machine.
      '';
    };
  };

  config = lib.mkIf (cfg.device != null) {
    disko.devices.disk.main = {
      type = "disk";
      inherit (cfg) device;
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
            content =
              if cfg.encrypt then
                {
                  type = "luks";
                  name = "cryptroot";
                  inherit (cfg) passwordFile;
                  settings.allowDiscards = true;
                  content = rootFs;
                }
              else
                rootFs;
          };
        };
      };
    };

    # Mémoire d'échange compressée en RAM (pas de partition swap)
    zramSwap.enable = lib.mkDefault true;
  };
}
