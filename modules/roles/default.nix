# Rôles : ce qu'est la machine (desktop, laptop, server, homelab).
# Chaque rôle active des fonctionnalités avec lib.mkDefault : une machine peut
# toujours en couper une (vabyz.features.<nom>.enable = false) ou en ajouter.
{ ... }:
{
  imports = [
    ./desktop.nix
    ./laptop.nix
    ./server.nix
    ./homelab.nix
  ];
}
