# Lecture des machines du parc : hosts/<nom>/settings.nix → options vabyz.*.
# Fichier statique (versionné) : les choix par machine sont dans hosts/<nom>/settings.nix.
inputs: rec {
  # Valeurs par défaut des réglages d'une machine (surchargées par hosts/<nom>/settings.nix).
  defaultSettings = {
    username = "vabyz971";
    gitUsername = "vabyz971";
    gitEmail = "";
    locale = "fr_FR.UTF-8";
    timezone = "America/Toronto";
    keyboardLayout = "fr,us";
    keyboardOptions = "grp:alt_shift_toggle";
    # "sops"  : hash du mot de passe dans secrets/secrets.yaml (même mot de passe partout)
    # "local" : hash dans /var/lib/vabyzos/password.hash, écrit par install.sh (hors git)
    passwordMode = "sops";
    # Rôles (modules/roles/) : desktop, laptop, server, homelab
    roles = [ ];
    # Matériel (modules/hardware/) : cpu = amd | intel | other ; gpu = nvidia | amd | intel | none
    cpu = "other";
    gpu = "none";
    # Fonctionnalités en plus de celles des rôles (modules/features/)
    features = [ ];
    # Modules home-manager (home/optional/)
    homeModules = [ ];
    # Disque partitionné par disko à l'installation (modules/core/disk.nix) :
    # "/dev/disk/by-id/…", ou null si la machine gère son partitionnement elle-même.
    disk = null;
    # Chiffrement LUKS de la partition racine (phrase de passe à chaque démarrage)
    encryptDisk = false;
  };

  # Machines = dossiers de hosts/ contenant un settings.nix.
  hostNames = builtins.attrNames (
    inputs.nixpkgs.lib.filterAttrs (
      name: type: type == "directory" && builtins.pathExists (inputs.self + "/hosts/${name}/settings.nix")
    ) (builtins.readDir (inputs.self + "/hosts"))
  );

  # Réglages communs à tout le parc (fleet.nix) : réseau, homelab...
  fleet =
    if builtins.pathExists (inputs.self + "/fleet.nix") then
      import (inputs.self + "/fleet.nix")
    else
      { };

  hostSettings =
    hostname:
    defaultSettings
    // {
      inherit hostname;
      hostName = "${hostname}-vabyz";
    }
    // import (inputs.self + "/hosts/${hostname}/settings.nix");

  # Traduit un settings.nix (format simple, écrit par install.sh et plus tard par
  # l'app Réglages) en options vabyz.*.
  settingsModule =
    s:
    { lib, ... }:
    {
      networking.hostName = s.hostName;
      vabyz.network = fleet.network or { };
      vabyz.sync = fleet.sync or { };
      vabyz.deploy = fleet.deploy or { };
      vabyz.monitoring = fleet.monitoring or { };
      vabyz.cache = fleet.cache or { };
      vabyz.fleet.machines = fleet.machines or [ ];
      vabyz = {
        host.name = s.hostname;
        user = {
          name = s.username;
          gitName = s.gitUsername;
          inherit (s) gitEmail passwordMode homeModules;
        };
        inherit (s) locale timezone roles;
        keyboard = {
          layout = s.keyboardLayout;
          options = s.keyboardOptions;
        };
        hardware = { inherit (s) cpu gpu; };
        disk = {
          device = s.disk;
          encrypt = s.encryptDisk;
        };
        features = lib.genAttrs s.features (_: {
          enable = true;
        });
      };
    };
}
