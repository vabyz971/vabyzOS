# desc: Surveillance du parc (Beszel) : agent sur chaque machine, tableau de bord sur le homelab
# Le hub Beszel (rôle homelab) se connecte par le VPN à l'agent de chaque machine
# listée dans fleet.nix (section monitoring). Tableau de bord : http://<homelab>.<baseDomain>:8090,
# joignable seulement par le VPN. Au premier accès, Beszel demande de créer le compte.
#
# L'agent n'accepte que le hub dont la clé publique est dans fleet.nix (monitoring.hubKey).
# Après le premier démarrage du serveur, l'obtenir avec :
#   sudo ssh-keygen -y -f /var/lib/beszel-hub/beszel_data/id_ed25519
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz;
  mon = cfg.monitoring;
  net = cfg.network;
  agentPort = 45876;
  isHub = lib.elem "homelab" cfg.roles;

  # Systèmes que le hub surveille (synchronisés au démarrage du hub)
  hubConfig = (pkgs.formats.yaml { }).generate "beszel-config.yml" {
    systems = map (name: {
      inherit name;
      host = "${name}.${net.baseDomain}";
      port = agentPort;
    }) mon.hosts;
  };

  # Vrai si le hub a au moins un compte (lancé depuis le dossier de données du hub)
  hasUsers = ''[ "$(${pkgs.sqlite}/bin/sqlite3 "file:beszel_data/data.db?mode=ro" 'select count(*) from users;' 2>/dev/null || echo 0)" -gt 0 ]'';

  # Avant le démarrage du hub : clé éventuelle, liste des machines si un compte existe
  hubPrepare = pkgs.writeShellScript "beszel-hub-prepare" (
    ''
      mkdir -p beszel_data
    ''
    + lib.optionalString (mon.hubKeyFile != null) ''
      if [ ! -e beszel_data/id_ed25519 ]; then
        install -m 0600 ${mon.hubKeyFile} beszel_data/id_ed25519
      fi
    ''
    + ''
      if ${hasUsers}; then
        install -m 0640 ${hubConfig} beszel_data/config.yml
      else
        rm -f beszel_data/config.yml
      fi
    ''
  );
in
{
  options.vabyz = {
    features.monitoring.enable = lib.mkEnableOption "Surveillance du parc (Beszel)";

    monitoring = {
      hubKey = mkOption {
        type = types.str;
        default = "";
        description = "Clé publique SSH du hub Beszel. Vide : l'agent n'est pas lancé.";
      };
      hubKeyFile = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Clé privée à installer pour le hub (sinon il en génère une au premier démarrage).";
      };
      hosts = mkOption {
        type = types.listOf types.str;
        default = config.vabyz.fleet.machines;
        description = "Machines (noms dans hosts/) affichées dans le tableau de bord.";
      };
      port = mkOption {
        type = types.port;
        default = 8090;
        description = "Port du tableau de bord Beszel sur le homelab.";
      };
    };
  };

  config = lib.mkMerge [
    # Toute machine du VPN est surveillée par défaut
    { vabyz.features.monitoring.enable = lib.mkDefault cfg.features.vpn.enable; }

    (lib.mkIf cfg.features.monitoring.enable {
      assertions = [
        {
          assertion = cfg.features.vpn.enable;
          message = "vabyz.features.monitoring a besoin du VPN du parc (vabyz.features.vpn.enable).";
        }
      ];

      warnings =
        lib.optional (mon.hubKey == "")
          "vabyz.monitoring.hubKey est vide : l'agent Beszel n'est pas lancé (voir modules/features/monitoring.nix).";

      # Agent : écoute sur 45876, port non ouvert (joignable seulement par tailscale0)
      services.beszel.agent = lib.mkIf (mon.hubKey != "") {
        enable = true;
        environment = {
          KEY = mon.hubKey;
          LISTEN = toString agentPort;
        };
        # Santé des disques (SMART) sur le serveur
        smartmon.enable = isHub;
      };
    })

    # Hub (tableau de bord) sur le homelab
    (lib.mkIf (cfg.features.monitoring.enable && isHub) {
      services.beszel.hub = {
        enable = true;
        host = "0.0.0.0"; # port non ouvert : joignable seulement par tailscale0
        inherit (mon) port;
        environment = {
          APP_URL = "http://${cfg.host.name}.${net.baseDomain}:${toString mon.port}";
          # Les machines de fleet.nix sont visibles par tous les comptes du hub
          SHARE_ALL_SYSTEMS = "true";
        };
      };

      systemd.services.beszel-hub.serviceConfig.ExecStartPre = lib.mkForce [
        # nixpkgs 26.05 lance aussi « history-sync », commande absente de Beszel 0.18
        "${config.services.beszel.hub.package}/bin/beszel-hub migrate up"
        hubPrepare
      ];

      # Le hub refuse les machines de config.yml tant qu'aucun compte n'existe : dès que
      # le compte est créé (premier accès au tableau de bord), on le redémarre pour les ajouter.
      systemd.services.beszel-hub-systems = {
        description = "Ajoute les machines du parc à Beszel après la création du compte";
        serviceConfig.Type = "oneshot";
        script = ''
          cd /var/lib/beszel-hub
          if [ ! -e beszel_data/config.yml ] && ${hasUsers}; then
            systemctl restart beszel-hub.service
          fi
        '';
      };
      systemd.timers.beszel-hub-systems = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnBootSec = "1min";
          OnUnitActiveSec = "1min";
        };
      };
    })
  ];
}
