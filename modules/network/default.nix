# Réseau du parc (jalon 2) : VPN Headscale/Tailscale entre toutes les machines.
# - serveur : rôle homelab → Headscale (+ Caddy et DNS dynamique en mode online)
# - clients : fonctionnalité « vpn » → rejoignent le VPN, SSH n'écoute plus que sur tailscale0
# Les valeurs communes viennent de fleet.nix (voir lib/default.nix).
{ config, lib, ... }:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz.network;
  hl = cfg.homelab;
in
{
  imports = [
    ./headscale.nix
    ./vpn-client.nix
  ];

  options.vabyz.fleet.machines = mkOption {
    type = types.listOf types.str;
    default = [ ];
    description = "Machines du parc (noms dans hosts/) : surveillées par Beszel, construites pour le cache.";
  };

  options.vabyz.network = {
    baseDomain = mkOption {
      type = types.str;
      default = "vabyz";
      description = "Domaine des noms MagicDNS dans le VPN (<machine>.<baseDomain>).";
    };

    homelab = {
      host = mkOption {
        type = types.str;
        default = "server";
        description = "Machine du flake qui héberge Headscale.";
      };
      exposure = mkOption {
        type = types.enum [
          "local"
          "online"
        ];
        default = "local";
        description = ''
          local  : Headscale en HTTP sur le réseau local (port 80), aucun port ouvert sur la box.
                   Le protocole de Tailscale reste chiffré de bout en bout. (Les clients
                   Tailscale n'acceptent le HTTP simple que sur le port 80.)
          online : Headscale derrière Caddy en HTTPS (443/TCP) + relais DERP (3478/UDP),
                   joignable depuis Internet.
        '';
      };
      address = mkOption {
        type = types.str;
        example = "hs.vabyzos.com";
        description = "local : IP ou nom du serveur sur le LAN. online : domaine public.";
      };
      port = mkOption {
        type = types.port;
        default = 8080;
        description = "Port interne de Headscale, derrière Caddy (jamais exposé).";
      };
      dns = {
        provider = mkOption {
          type = types.enum [
            "none"
            "cloudflare"
          ];
          default = "none";
          description = "Fournisseur du DNS dynamique (mode online).";
        };
        apiTokenFile = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "Fichier contenant le token d'API du fournisseur DNS (ex : secret sops).";
        };
      };
      tls = mkOption {
        type = types.nullOr (
          types.submodule {
            options = {
              certFile = mkOption { type = types.str; };
              keyFile = mkOption { type = types.str; };
            };
          }
        );
        default = null;
        description = ''
          Mode online : certificat fourni au lieu de Let's Encrypt (Caddy le demande sinon
          automatiquement). Utile pour les tests ou un certificat existant.
        '';
      };
    };

    loginServer = mkOption {
      type = types.str;
      readOnly = true;
      default = if hl.exposure == "online" then "https://${hl.address}" else "http://${hl.address}";
      defaultText = lib.literalMD "déduit de `homelab.exposure`, `address` et `port`";
      description = "Adresse de Headscale utilisée par les clients Tailscale.";
    };

    watchdogSeconds = mkOption {
      type = types.ints.positive;
      default = 120;
      description = ''
        Durée (secondes) au-delà de laquelle un client coupé du serveur Headscale redémarre
        tailscaled (voir vabyz-vpn-watchdog dans vpn-client.nix).
      '';
    };

    authKeyFile = mkOption {
      type = types.nullOr types.str;
      default = "/var/lib/vabyzos/vpn-authkey";
      description = ''
        Clé de pré-autorisation Headscale (fichier). S'il existe au démarrage, la machine
        rejoint le VPN toute seule, puis le fichier est supprimé. install.sh l'y dépose
        lors d'une installation à distance (clé à usage unique, valable 1 h).
      '';
    };
  };
}
