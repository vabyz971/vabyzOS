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

    # Surveillance : si la machine reste coupée du serveur Headscale plus de
    # vabyz.network.watchdogSeconds, on redémarre tailscaled.
    # En mode local (Headscale en HTTP sur le port 80), une connexion coupée (redémarrage de
    # Headscale lors d'une mise à jour, redémarrage du serveur) fait passer le client
    # Tailscale en « port 443 forcé » tant qu'il réessaie à moins de 2 min d'intervalle,
    # c'est-à-dire pour toujours (control/controlhttp, forceNoise443). Seul un redémarrage
    # de tailscaled efface cet état.
    systemd.services.vabyz-vpn-watchdog = {
      description = "vabyzOS : relance Tailscale s'il reste coupé du serveur du VPN";
      after = [ "tailscaled.service" ];
      path = [
        config.services.tailscale.package
        pkgs.jq
        pkgs.coreutils
        pkgs.systemd
      ];
      serviceConfig.Type = "oneshot";
      script = ''
        mark=/run/vabyz-vpn-offline
        state=$(tailscale status --json 2>/dev/null) || exit 0
        # Pas encore dans le VPN (clé manquante...) : rien à surveiller
        [ "$(jq -r .BackendState <<<"$state")" = Running ] || { rm -f $mark; exit 0; }
        if [ "$(jq -r .Self.Online <<<"$state")" = true ]; then
          rm -f $mark
          exit 0
        fi
        [ -e $mark ] || { touch $mark; exit 0; }
        age=$(( $(date +%s) - $(stat -c %Y $mark) ))
        if [ "$age" -ge ${toString cfg.watchdogSeconds} ]; then
          echo "Coupé du serveur du VPN depuis $age s : redémarrage de tailscaled"
          rm -f $mark
          systemctl restart tailscaled.service
        fi
      '';
    };
    systemd.timers.vabyz-vpn-watchdog = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "2min";
        OnUnitActiveSec = "30s";
      };
    };

    # Tout ce qui arrive par le VPN est accepté ; les services (SSH, Syncthing, KDE Connect...)
    # ne s'ouvrent pas sur le LAN ni sur Internet (voir features/ssh.nix).
    networking.firewall.trustedInterfaces = [ config.services.tailscale.interfaceName ];
  };
}
