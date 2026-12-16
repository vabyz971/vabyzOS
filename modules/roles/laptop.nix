# Rôle laptop : s'ajoute à desktop sur les machines à batterie.
{ config, lib, ... }:
{
  config = lib.mkIf (lib.elem "laptop" config.vabyz.roles) {
    networking.networkmanager.wifi.powersave = true;
  };
}
