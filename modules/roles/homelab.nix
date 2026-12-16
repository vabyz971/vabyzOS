# Rôle homelab : le serveur allumé en permanence, centre du parc.
# Jalon 2 : Headscale (derrière Caddy), cache binaire Nix et vabyz-fleetd viendront ici.
{ config, lib, ... }:
{
  config = lib.mkIf (lib.elem "homelab" config.vabyz.roles) {
    # Surveillance des disques (SMART) : base des alertes du futur Moniteur
    services.smartd.enable = true;
  };
}
