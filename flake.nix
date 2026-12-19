{
  description = "VabyzOS by vabyz971";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    niri = {
      url = "github:sodiboo/niri-flake";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    noctalia-greeter = {
      url = "github:noctalia-dev/noctalia-greeter";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    # Gestionnaire de fichiers Wayland de Noctalia (en attendant celui de vabyzOS)
    luciole = {
      url = "github:noctalia-dev/luciole";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Déploiement GitOps : chaque machine applique les commits poussés sur GitHub
    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Compilation du workspace Cargo (crates/) avec Nix
    crane.url = "github:ipetkov/crane";

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      helpers = import ./lib inputs;
      # crane suit nixpkgs-unstable (il demande une version plus récente que la stable)
      rust = import ./nix/rust.nix {
        inherit inputs;
        pkgs = inputs.nixpkgs-unstable.legacyPackages.${system};
      };

      # Une machine = un dossier hosts/<nom>/ avec settings.nix (généré par install.sh :
      # rôles, matériel, fonctionnalités, disque) et, selon le cas :
      # - facter.json  : matériel détecté par nixos-facter (installation par install.sh) ;
      # - hardware.nix : matériel détecté par nixos-generate-config (machines plus anciennes) ;
      # - default.nix  : réglages propres à la machine (facultatif).
      mkHost =
        hostname:
        let
          dir = ./hosts/${hostname};
          optional = file: nixpkgs.lib.optional (builtins.pathExists (dir + "/${file}")) (dir + "/${file}");
        in
        nixpkgs.lib.nixosSystem {
          modules = [
            { nixpkgs.hostPlatform = system; }
            self.nixosModules.default
            (helpers.settingsModule (helpers.hostSettings hostname))
          ]
          ++ optional "default.nix"
          ++ optional "hardware.nix"
          ++ nixpkgs.lib.optional (builtins.pathExists (dir + "/facter.json")) {
            hardware.facter.reportPath = dir + "/facter.json";
          };
        };
    in
    {
      # Tout vabyzOS en un module : options vabyz.* (rôles, matériel, fonctionnalités)
      nixosModules.default = import ./modules inputs;

      nixosConfigurations = nixpkgs.lib.genAttrs helpers.hostNames mkHost;

      packages.${system} = rust.packages;

      # `nix flake check` : évalue toutes les machines, teste le workspace Rust et simule le VPN
      checks.${system} = rust.checks // {
        # Simulation du réseau du parc (jalon 2) dans des VM sur un réseau interne
        vpn-local = import ./nix/tests/vpn.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
          exposure = "local";
        };
        vpn-online = import ./nix/tests/vpn.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
          exposure = "online";
        };
        # Jalon 3 : Syncthing entre les machines du VPN
        sync = import ./nix/tests/sync.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
        # Jalon 3 : déploiement automatique depuis un dépôt Git
        comin = import ./nix/tests/comin.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
        # Jalon 3 : surveillance du parc (Beszel)
        monitoring = import ./nix/tests/monitoring.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
        # Jalon 3 : cache binaire du parc (harmonia)
        cache = import ./nix/tests/cache.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
        # Jalon 5 : état du parc (vabyz-fleetd + vabyz status)
        fleet = import ./nix/tests/fleet.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
        # Jalon 4 : partitionnement standard (disko), en clair et chiffré
        disk = import ./nix/tests/disk.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
        # Jalon 3 : tableau de bord du serveur (Homepage + Cockpit)
        dashboard = import ./nix/tests/dashboard.nix {
          inherit self pkgs;
          inherit (nixpkgs) lib;
        };
      };

      devShells.${system}.default = rust.devShell;

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
