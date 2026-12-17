# desc: Cache binaire du parc (harmonia) : les machines téléchargent ce que le serveur a construit
# Sur le homelab : harmonia sert /nix/store sur http://<homelab>.<baseDomain>:5000 (VPN uniquement),
# signé par une clé générée au premier démarrage. Le serveur construit aussi les systèmes de
# toutes les machines du parc (fleet.nix, machines) après chaque déploiement et chaque nuit.
# Sur les autres machines : le cache est utilisé dès que sa clé publique est dans fleet.nix
# (cache.publicKey). L'obtenir sur le serveur avec : cat /var/lib/vabyz-cache/cache-key.pub
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz;
  c = cfg.cache;
  net = cfg.network;
  isHub = lib.elem "homelab" cfg.roles;
  stateDir = "/var/lib/vabyz-cache";
  keyName = "${cfg.host.name}.${net.baseDomain}-1";
  url = "http://${net.homelab.host}.${net.baseDomain}:${toString c.port}";
  nix = "${config.nix.package}/bin/nix --extra-experimental-features 'nix-command flakes'";

  # Construit le système de chaque machine du parc (les liens gardent les résultats
  # à l'abri du ramasse-miettes)
  warm = pkgs.writeShellScript "vabyz-cache-warm" ''
    mkdir -p ${stateDir}/systems
    failed=0
    for host in ${lib.escapeShellArgs cfg.fleet.machines}; do
      echo "Construction de $host"
      ${nix} build --out-link "${stateDir}/systems/$host" \
        "git+${cfg.deploy.url}?ref=${cfg.deploy.branch}#nixosConfigurations.$host.config.system.build.toplevel" \
        || failed=1
    done
    exit $failed
  '';
in
{
  options.vabyz = {
    features.cache.enable = lib.mkEnableOption "Cache binaire du parc (harmonia)";

    cache = {
      publicKey = mkOption {
        type = types.str;
        default = "";
        description = "Clé publique du cache du homelab. Vide : les machines ne l'utilisent pas.";
      };
      secretKeyFile = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Clé de signature à utiliser (sinon générée au premier démarrage du serveur).";
      };
      port = mkOption {
        type = types.port;
        default = 5000;
        description = "Port du cache sur le homelab.";
      };
      warm = mkOption {
        type = types.bool;
        default = true;
        description = "Le homelab construit les systèmes de toutes les machines du parc.";
      };
    };
  };

  config = lib.mkMerge [
    # Toute machine du VPN profite du cache par défaut
    { vabyz.features.cache.enable = lib.mkDefault cfg.features.vpn.enable; }

    # Client : le cache du homelab passe avant cache.nixos.org (priorité 30 contre 40)
    (lib.mkIf (cfg.features.cache.enable && !isHub && c.publicKey != "") {
      nix.settings = {
        extra-substituters = [ "${url}?priority=30" ];
        extra-trusted-public-keys = [ c.publicKey ];
        # Hors de la maison sans VPN : abandonner vite et passer aux autres caches
        connect-timeout = 5;
        fallback = true;
      };
    })

    # Serveur : harmonia
    (lib.mkIf (cfg.features.cache.enable && isHub) {
      assertions = [
        {
          assertion = cfg.features.vpn.enable;
          message = "vabyz.features.cache a besoin du VPN du parc (vabyz.features.vpn.enable).";
        }
      ];

      # Clé de signature générée une fois, jamais dans le dépôt
      systemd.services.vabyz-cache-key = lib.mkIf (c.secretKeyFile == null) {
        description = "Clé de signature du cache binaire du parc";
        wantedBy = [ "multi-user.target" ];
        before = [ "harmonia.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          mkdir -p ${stateDir}
          if [ ! -e ${stateDir}/cache-key ]; then
            (umask 077; ${nix} key generate-secret --key-name ${keyName} > ${stateDir}/cache-key)
            ${nix} key convert-secret-to-public < ${stateDir}/cache-key > ${stateDir}/cache-key.pub
          fi
        '';
      };
      systemd.services.harmonia = {
        requires = lib.optional (c.secretKeyFile == null) "vabyz-cache-key.service";
        after = lib.optional (c.secretKeyFile == null) "vabyz-cache-key.service";
      };

      services.harmonia.cache = {
        enable = true;
        signKeyPaths = [
          (if c.secretKeyFile != null then c.secretKeyFile else "${stateDir}/cache-key")
        ];
        # Port non ouvert : joignable seulement par tailscale0
        settings = {
          bind = "[::]:${toString c.port}";
          priority = 30;
        };
      };

      # Construction des systèmes du parc : chaque nuit, et après chaque déploiement Comin
      systemd.services.vabyz-cache-warm = lib.mkIf c.warm {
        description = "Construit les systèmes du parc pour le cache binaire";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        path = [ pkgs.git ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = warm;
          Nice = 10;
          IOSchedulingClass = "idle";
        };
      };
      systemd.timers.vabyz-cache-warm = lib.mkIf c.warm {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "03:00";
          Persistent = true;
        };
      };
      services.comin.postDeploymentCommand = lib.mkIf (c.warm && cfg.features.comin.enable) (
        pkgs.writeShellScript "vabyz-after-deploy" ''
          ${config.systemd.package}/bin/systemctl start --no-block vabyz-cache-warm.service
        ''
      );
    })
  ];
}
