# Module NixOS racine de vabyzOS, exposé par le flake comme nixosModules.default.
# C'est une fonction des inputs du flake : les modules tiers sont importés ici une fois
# pour toutes, et `inputs` / `pkgs-unstable` sont fournis aux sous-modules comme arguments.
# Tout ce qui s'active passe par les options vabyz.* (voir options.nix).
inputs:
{ config, ... }:
{
  imports = [
    # Modules tiers : importés sans rien activer, chacun reste derrière son option enable
    inputs.home-manager.nixosModules.home-manager
    inputs.sops-nix.nixosModules.sops
    inputs.disko.nixosModules.disko
    inputs.noctalia.nixosModules.default
    inputs.noctalia-greeter.nixosModules.default
    inputs.blip.nixosModules.default
    inputs.comin.nixosModules.comin

    ./options.nix
    ./core
    ./hardware
    ./roles
    ./features
    ./network
  ];

  _module.args = {
    inherit inputs;
    # import (et non legacyPackages) pour que allowUnfree s'applique aussi à unstable
    pkgs-unstable = import inputs.nixpkgs-unstable {
      inherit (config.nixpkgs.hostPlatform) system;
      config.allowUnfree = true;
    };
  };
}
