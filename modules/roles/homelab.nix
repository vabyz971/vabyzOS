# Rôle homelab : le serveur allumé en permanence, centre du parc.
# Jalon 2 : Headscale (modules/network/headscale.nix). Jalon 3 : copie Syncthing.
# Cache binaire Nix et vabyz-fleetd viendront ici.
{ config, lib, ... }:
{
  config = lib.mkIf (lib.elem "homelab" config.vabyz.roles) {
    # Surveillance des disques (SMART) : base des alertes du futur Moniteur
    services.smartd.enable = true;

    # Le serveur rejoint aussi son propre VPN (administration par server.vabyz)
    vabyz.features.vpn.enable = lib.mkDefault true;

    # Copie toujours allumée des dossiers synchronisés : les portables se
    # synchronisent même quand le PC fixe est éteint
    vabyz.features.syncthing.enable = lib.mkDefault true;
  };
}
