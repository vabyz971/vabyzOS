# Rôle server : machine sans écran, administrée à distance.
{ config, lib, ... }:
{
  config = lib.mkIf (lib.elem "server" config.vabyz.roles) {
    vabyz.features.ssh.enable = lib.mkDefault true;

    # Pas d'interface graphique ni de mise en veille
    systemd.sleep.extraConfig = ''
      AllowSuspend=no
      AllowHibernation=no
    '';

    networking.firewall.enable = true;
  };
}
