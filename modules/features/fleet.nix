# desc: État du parc : démon vabyz-fleetd et commande « vabyz status » (par le VPN)
# Chaque machine du VPN sert son état (génération NixOS, version, déploiement Comin,
# redémarrage à faire) ; le serveur du parc assemble celui de toutes les machines avec
# Headscale. Port non ouvert dans le pare-feu : joignable seulement par tailscale0.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz;
  net = cfg.network;
  isHub = cfg.host.name == net.homelab.host;
  vabyz = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.vabyz;

  # Lu par vabyz-fleetd et par la CLI (crates/vabyz-core/src/fleet.rs, struct Config)
  fleetConfig = {
    inherit (cfg.host) name;
    inherit (cfg.fleet) port;
    inherit (net) baseDomain;
    hubHost = net.homelab.host;
    inherit (cfg.fleet) machines;
    cominMetrics =
      if cfg.features.comin.enable then
        "http://127.0.0.1:${toString config.services.comin.exporter.port}/metrics"
      else
        null;
    headscale = if isHub then lib.getExe config.services.headscale.package else null;
  };
in
{
  options.vabyz = {
    features.fleet.enable = lib.mkEnableOption "État du parc (vabyz-fleetd, vabyz status)";
    fleet.port = mkOption {
      type = types.port;
      default = 7070;
      description = "Port de vabyz-fleetd (agent et hub), joignable seulement par le VPN.";
    };
  };

  config = lib.mkMerge [
    # Actif dès que la machine est dans le VPN
    { vabyz.features.fleet.enable = lib.mkDefault cfg.features.vpn.enable; }

    (lib.mkIf cfg.features.fleet.enable {
      environment.systemPackages = [ vabyz ];
      environment.etc."vabyzos/fleet.json".text = builtins.toJSON fleetConfig;

      systemd.services.vabyz-fleetd = {
        description = "vabyzOS : état du parc (vabyz-fleetd)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ] ++ lib.optional isHub "headscale.service";
        wants = [ "network-online.target" ];
        restartTriggers = [ config.environment.etc."vabyzos/fleet.json".source ];
        serviceConfig = {
          ExecStart = "${lib.getExe' vabyz "vabyz-fleetd"} /etc/vabyzos/fleet.json";
          Restart = "on-failure";
          # Lecture seule : aucun droit particulier, sauf le socket de Headscale sur le hub
          DynamicUser = true;
          SupplementaryGroups = lib.optional isHub "headscale";
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          NoNewPrivileges = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
        };
      };
    })
  ];
}
