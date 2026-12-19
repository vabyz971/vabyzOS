# Client du VPN : activé par la fonctionnalité « vpn » (modules/features/vpn.nix).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.vabyz.network;
in
{
  config = lib.mkIf config.vabyz.features.vpn.enable {
    services.tailscale = {
      enable = true;
      openFirewall = true; # port UDP de Tailscale, pour les connexions directes
      # Pas de journaux envoyés à log.tailscale.com : rien ne sort du parc
      disableUpstreamLogging = true;
      inherit (cfg) authKeyFile;
      # Utilisés par le service qui rejoint le VPN au démarrage (si authKeyFile est fourni)
      extraUpFlags = [
        "--login-server=${cfg.loginServer}"
        # Nom MagicDNS = nom de la machine dans le flake : laptop.vabyz, server.vabyz...
        "--hostname=${config.vabyz.host.name}"
      ];
    };

    # Sans clé (secret absent), ne pas tenter de connexion : sinon le service bascule en
    # connexion interactive et bloque jusqu'à son délai d'expiration (5 min)
    # Une fois la machine dans le VPN, la clé (à usage unique) ne sert plus : on l'efface.
    systemd.services.tailscaled-autoconnect = lib.mkIf (cfg.authKeyFile != null) {
      unitConfig.ConditionPathExists = cfg.authKeyFile;
      serviceConfig.ExecStartPost = "-${pkgs.coreutils}/bin/rm -f ${cfg.authKeyFile}";
    };

    # Tout ce qui arrive par le VPN est accepté ; les services (SSH, Syncthing, KDE Connect...)
    # ne s'ouvrent pas sur le LAN ni sur Internet (voir features/ssh.nix).
    networking.firewall.trustedInterfaces = [ config.services.tailscale.interfaceName ];
  };
}
