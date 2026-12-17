# Rôle homelab : le serveur allumé en permanence, centre du parc.
# Jalon 2 : Headscale (modules/network/headscale.nix). Cache binaire Nix et vabyz-fleetd viendront ici.
{ config, lib, ... }:
{
  config = lib.mkIf (lib.elem "homelab" config.vabyz.roles) {
    # Surveillance des disques (SMART) : base des alertes du futur Moniteur
    services.smartd.enable = true;

    # Le serveur rejoint aussi son propre VPN (administration par server.vabyz)
    vabyz.features.vpn.enable = lib.mkDefault true;
  };
}
