# Simulation du jalon 4 : partitionnement standard (modules/core/disk.nix) tel que
# nixos-anywhere l'applique, sur un disque vierge, en clair et chiffré (LUKS).
#   nix build .#checks.x86_64-linux.disk -L
#
# Vérifie : partition de démarrage vfat privée (umask 0077), racine ext4, conteneur
# LUKS ouvert avec la phrase de passe et refusé avec une autre.
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };

  # Machine de test avec un second disque vierge (/dev/vdb) à partitionner
  diskMachine =
    name: encrypt:
    common.machine name {
      vabyz.disk = {
        device = "/dev/vdb";
        inherit encrypt;
      };
      # Les scripts disko sont produits, mais la VM garde son propre disque système
      disko.enableConfig = false;
      virtualisation.emptyDiskImages = [ 4096 ];
      environment.systemPackages = [ pkgs.cryptsetup ];
    };

  # Une vraie machine du parc avec chiffrement : l'initrd doit ouvrir cryptroot et / y être monté
  encrypted =
    (self.nixosConfigurations.chromebook.extendModules {
      modules = [ { vabyz.disk.encrypt = lib.mkForce true; } ];
    }).config;
  luksOk =
    encrypted.boot.initrd.luks.devices.cryptroot.device == "/dev/disk/by-partlabel/disk-main-root"
    && encrypted.fileSystems."/".device == "/dev/mapper/cryptroot";
in
assert lib.assertMsg luksOk "disk.nix : l'initrd n'ouvre pas cryptroot ou / n'y est pas monté.";
pkgs.testers.runNixOSTest {
  name = "vabyz-disk";
  node.pkgsReadOnly = false;

  nodes = {
    plain = diskMachine "plain" false;
    crypt = diskMachine "crypt" true;
  };

  testScript =
    { nodes, ... }:
    let
      scripts = n: nodes.${n}.system.build;
    in
    ''
      start_all()

      with subtest("Disque en clair : ESP vfat + racine ext4"):
          plain.wait_for_unit("multi-user.target")
          plain.succeed("${(scripts "plain").formatScript}")
          plain.succeed("${(scripts "plain").mountScript}")
          plain.succeed("findmnt -no FSTYPE /mnt | grep -qx ext4")
          plain.succeed("findmnt -no FSTYPE /mnt/boot | grep -qx vfat")
          plain.succeed("findmnt -no OPTIONS /mnt/boot | grep -q 'fmask=0077'")
          plain.succeed("test -e /dev/disk/by-partlabel/disk-main-ESP")
          plain.succeed("test -e /dev/disk/by-partlabel/disk-main-root")
          plain.fail("cryptsetup isLuks /dev/disk/by-partlabel/disk-main-root")

      with subtest("Disque chiffré : la racine est dans un conteneur LUKS"):
          crypt.wait_for_unit("multi-user.target")
          # Fichier fourni par nixos-anywhere --disk-encryption-keys pendant l'installation
          crypt.succeed("printf 'phrase de test' > /tmp/vabyz-disk.key")
          crypt.succeed("${(scripts "crypt").formatScript}")
          crypt.succeed("${(scripts "crypt").mountScript}")
          crypt.succeed("cryptsetup isLuks /dev/disk/by-partlabel/disk-main-root")
          crypt.succeed("findmnt -no SOURCE /mnt | grep -q cryptroot")
          crypt.succeed("findmnt -no FSTYPE /mnt | grep -qx ext4")
          crypt.succeed("findmnt -no OPTIONS /mnt/boot | grep -q 'fmask=0077'")

      with subtest("La phrase de passe ouvre le disque, une autre est refusée"):
          crypt.succeed("umount -R /mnt && cryptsetup close cryptroot")
          crypt.fail("printf 'mauvaise' | cryptsetup open --test-passphrase --key-file - /dev/disk/by-partlabel/disk-main-root")
          crypt.succeed("printf 'phrase de test' | cryptsetup open --test-passphrase --key-file - /dev/disk/by-partlabel/disk-main-root")
    '';
}
