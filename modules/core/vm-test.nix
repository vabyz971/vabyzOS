# VM de test : `nixos-rebuild build-vm --flake .#<machine>` (ou l'alias vvm).
# Ces réglages ne s'appliquent QU'À la VM (virtualisation.vmVariant), jamais à la vraie machine.
# Le store Nix de l'hôte est partagé : la VM démarre vite et ne recompile rien.
{ config, lib, ... }:
let
  user = config.vabyz.user.name;
in
{
  virtualisation.vmVariant = {
    virtualisation = {
      memorySize = 4096; # Mo
      cores = 4;
      diskSize = 8192; # Mo, pour /home et l'état de la VM
      # Accélération 3D (virgl) pour que niri tourne correctement
      qemu.options = [
        "-device virtio-vga-gl"
        "-display gtk,gl=on"
      ];
    };

    # La VM n'a pas la clé age : pas de déchiffrement sops, mot de passe de test fixe
    system.activationScripts.setupSecretsForUsers = lib.mkForce "";
    users.users.${user} = {
      hashedPasswordFile = lib.mkForce null;
      password = "test";
    };

    # Curseur matériel du GPU virtuel affiché à l'envers : curseur dessiné par logiciel
    # - greeter Noctalia (compositeur wlroots)
    environment.sessionVariables.WLR_NO_HARDWARE_CURSORS = "1";
    systemd.services.greetd.environment.WLR_NO_HARDWARE_CURSORS = "1";
    # - niri (Smithay)
    home-manager.users.${user}.programs.niri.settings.debug.disable-cursor-plane = [ ];

    # Pas de mise à jour automatique ni de nettoyage dans une VM jetable
    system.autoUpgrade.enable = lib.mkForce false;
    # La VM de test garde la config construite localement (pas de déploiement depuis GitHub)
    vabyz.features.comin.enable = lib.mkForce false;
  };
}
