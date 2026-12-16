# Services communs à toutes les machines (le son, le Bluetooth et l'énergie sont dans le rôle desktop).
{ ... }:
{
  security.polkit.enable = true;

  # Configure network proxy if necessary
  # networking.proxy.default = "http://user:password@proxy:port/";
  # networking.proxy.noProxy = "127.0.0.1,localhost,internal.domain";

  # Enable networking (networking.hostName vient de hosts/<nom>/settings.nix)
  networking.networkmanager.enable = true;
}
