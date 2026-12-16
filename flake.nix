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

    blip = {
      url = "github:blip-net/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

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

      # Une machine = un dossier hosts/<nom>/ avec settings.nix (généré par install.sh :
      # rôles, matériel, fonctionnalités), hardware.nix et default.nix (réglages propres).
      mkHost =
        hostname:
        nixpkgs.lib.nixosSystem {
          modules = [
            { nixpkgs.hostPlatform = system; }
            self.nixosModules.default
            (helpers.settingsModule (helpers.hostSettings hostname))
            ./hosts/${hostname}
            ./hosts/${hostname}/hardware.nix
          ];
        };
    in
    {
      # Tout vabyzOS en un module : options vabyz.* (rôles, matériel, fonctionnalités)
      nixosModules.default = import ./modules inputs;

      nixosConfigurations = nixpkgs.lib.genAttrs helpers.hostNames mkHost;

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
