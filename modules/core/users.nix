{
  pkgs,
  lib,
  inputs,
  config,
  ...
}:

let
  user = config.vabyz.user;

  # Modules home-manager : home/core/ pour tous, home/optional/<nom>(.nix) à la carte.
  homeCore = ../../home/core;
  homeMod =
    name:
    if builtins.pathExists ../../home/optional/${name}.nix then
      ../../home/optional/${name}.nix
    else
      ../../home/optional/${name};

  userRegistry = {
    # Utilisateur principal (vabyz.user, rempli depuis hosts/<nom>/settings.nix)
    ${user.name} = {
      inherit (user) description;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "adbusers"
        "docker"
        "libvirtd"
        "i2c"
      ];
      isNormalUser = true;
      shell = pkgs.zsh;
      homeModules = [ homeCore ] ++ map homeMod user.homeModules;
    };

    # Exemple d'un deuxième utilisateur
    # mika = {
    #   description = "Mikael";
    #   extraGroups = [ "wheel" "networkmanager" "video" ];
    #   isNormalUser = true;
    #   shell = pkgs.zsh;
    #   homeModules = [ homeCore ];
    # };
  };
in
{
  users.mutableUsers = false;

  # Génération dynamique des utilisateurs NixOS
  users.users = lib.mapAttrs (username: userConfig: {
    inherit (userConfig)
      description
      isNormalUser
      extraGroups
      shell
      ;

    # sops : secret chiffré du dépôt / local : fichier écrit par install.sh (hors git)
    hashedPasswordFile =
      if user.passwordMode == "sops" then
        config.sops.secrets."secret/users/${username}".path
      else
        "/var/lib/vabyzos/password.hash";

  }) userRegistry;

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    # Les modules home lisent les réglages de la machine via osConfig.vabyz.*
    extraSpecialArgs = { inherit inputs; };

    users = lib.mapAttrs (username: userConfig: {
      imports = userConfig.homeModules;

      home = {
        inherit username;
        homeDirectory = "/home/${username}";
        stateVersion = "26.05"; # Définit l'ancre de version pour tous profils
      };
    }) userRegistry;
  };
}
