# desc: Tableau de bord du serveur (Homepage + Cockpit), joignable seulement par le VPN
# Sur le homelab :
#   - http://<homelab>.<baseDomain>         page d'accueil (Homepage) : services du parc et état du serveur
#   - http://<homelab>.<baseDomain>:9090    administration (Cockpit) : services, journaux, stockage, terminal
# Connexion à Cockpit avec le compte et le mot de passe de l'utilisateur du serveur.
{ config, lib, ... }:
let
  cfg = config.vabyz;
  net = cfg.network;
  host = "${cfg.host.name}.${net.baseDomain}";
  homepagePort = config.services.homepage-dashboard.listenPort;
  cockpitPort = config.services.cockpit.port;
  isHub = lib.elem "homelab" cfg.roles;

  tile = name: attrs: { ${name} = attrs; };
in
{
  options.vabyz.features.dashboard.enable =
    lib.mkEnableOption "Tableau de bord du serveur (Homepage + Cockpit)";

  config = lib.mkMerge [
    { vabyz.features.dashboard.enable = lib.mkDefault (isHub && cfg.features.vpn.enable); }

    (lib.mkIf cfg.features.dashboard.enable {
      assertions = [
        {
          assertion = cfg.features.vpn.enable;
          message = "vabyz.features.dashboard a besoin du VPN du parc (vabyz.features.vpn.enable).";
        }
      ];

      services.homepage-dashboard = {
        enable = true;
        # Derrière Caddy, port non ouvert
        allowedHosts = host;
        settings = {
          title = "vabyzOS — ${cfg.host.name}";
          language = "fr";
          theme = "dark";
          color = "slate";
          headerStyle = "clean";
        };
        widgets = [
          {
            resources = {
              cpu = true;
              memory = true;
              disk = "/";
              uptime = true;
            };
          }
          {
            datetime = {
              text_size = "xl";
              format = {
                dateStyle = "long";
                timeStyle = "short";
              };
            };
          }
        ];
        services = [
          {
            "Parc" =
              lib.optional cfg.features.monitoring.enable (
                tile "Surveillance" {
                  description = "Beszel : état de toutes les machines";
                  href = "http://${host}:${toString cfg.monitoring.port}";
                  siteMonitor = "http://127.0.0.1:${toString cfg.monitoring.port}/api/health";
                  icon = "beszel.png";
                }
              )
              ++ lib.optional cfg.features.cache.enable (
                tile "Cache binaire" {
                  description = "harmonia : paquets construits par le serveur";
                  href = "http://${host}:${toString cfg.cache.port}";
                  siteMonitor = "http://127.0.0.1:${toString cfg.cache.port}/nix-cache-info";
                  icon = "nixos.png";
                }
              );
          }
          {
            "Serveur" = [
              (tile "Administration" {
                description = "Cockpit : services, journaux, stockage, terminal";
                href = "http://${host}:${toString cockpitPort}";
                siteMonitor = "http://127.0.0.1:${toString cockpitPort}";
                icon = "cockpit.png";
              })
            ];
          }
        ];
      };

      # http://<serveur>.<baseDomain> → Homepage, seulement depuis le VPN (adresses Tailscale)
      services.caddy = {
        enable = true;
        virtualHosts."http://${host}".extraConfig = ''
          @vpn remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48
          handle @vpn {
            reverse_proxy 127.0.0.1:${toString homepagePort}
          }
          respond 403
        '';
      };

      services.cockpit = {
        enable = true;
        # Port non ouvert : joignable seulement par tailscale0. HTTP simple : le VPN chiffre déjà.
        allowed-origins = [
          "http://${host}:${toString cockpitPort}"
          "https://${host}:${toString cockpitPort}"
        ];
        settings.WebService.AllowUnencrypted = true;
      };
    })
  ];
}
