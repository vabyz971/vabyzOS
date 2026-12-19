{ ... }:
{
  imports = [
    ./boot.nix
    ./disk.nix
    ./services.nix
    ./sops.nix
    ./users.nix
    ./pkgs.nix
    ./cachix.nix
    ./vm-test.nix
  ];
}
