# Serveur du VPN : Headscale sur la machine au rôle homelab.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.vabyz.network;
  hl = cfg.homelab;
  online = hl.exposure == "online";
  stunPort = 3478;
in
{
  config = lib.mkIf (lib.elem "homelab" config.vabyz.roles) (
    lib.mkMerge [
      {
        services.headscale = {
          enable = true;
          # Seul Caddy parle à Headscale (HTTP sur 80 en local, HTTPS sur 443 en online)
          address = "127.0.0.1";
          inherit (hl) port;
          settings = {
            server_url = cfg.loginServer;
            # Socket de la CLI ouvert au groupe headscale (vabyz-fleetd du hub : headscale nodes list)
            unix_socket_permission = "0770";
            dns = {
              magic_dns = true;
              base_domain = cfg.baseDomain;
              # Ne remplace pas le DNS des machines : seuls les noms du VPN passent par MagicDNS
              override_local_dns = false;
            };
            # Relais DERP intégré : aucun serveur tiers (pas de DERP publics de Tailscale)
            derp = {
              server = {
                enabled = true;
                region_id = 999;
                region_code = "vabyz";
                region_name = "vabyzOS homelab";
                stun_listen_addr = "0.0.0.0:${toString stunPort}";
              };
              urls = [ ];
            };
          };
        };

        # Commande headscale (utilisateurs, clés de pré-autorisation, machines)
        environment.systemPackages = [ config.services.headscale.package ];

        networking.firewall.allowedUDPPorts = [ stunPort ];
      }

      # Mode local : Caddy en HTTP sur le port 80, pour toute adresse (nom ou IP du serveur)
      (lib.mkIf (!online) {
        services.caddy = {
          enable = true;
          virtualHosts."http://".extraConfig = ''
            reverse_proxy 127.0.0.1:${toString hl.port}
          '';
        };
        networking.firewall.allowedTCPPorts = [ 80 ];
      })

      # Mode online : Caddy en HTTPS devant Headscale
      (lib.mkIf online {
        services.caddy = {
          enable = true;
          virtualHosts.${hl.address}.extraConfig = ''
            ${lib.optionalString (hl.tls != null) "tls ${hl.tls.certFile} ${hl.tls.keyFile}"}
            reverse_proxy 127.0.0.1:${toString hl.port}
          '';
        };
        # Seuls ports exposés à Internet : 443 (Headscale, certificat TLS) et 3478/UDP (DERP)
        networking.firewall.allowedTCPPorts = [ 443 ];
      })

      # DNS dynamique : met à jour l'enregistrement quand l'IP de la box change
      (lib.mkIf (online && hl.dns.provider == "cloudflare") {
        assertions = [
          {
            assertion = hl.dns.apiTokenFile != null;
            message = "vabyz.network.homelab.dns : le fournisseur cloudflare demande apiTokenFile.";
          }
        ];
        services.cloudflare-dyndns = {
          enable = true;
          domains = [ hl.address ];
          apiTokenFile = hl.dns.apiTokenFile;
          # Nuage gris obligatoire : le proxy Cloudflare casse le protocole de Tailscale
          proxied = false;
        };
      })
    ]
  );
}
