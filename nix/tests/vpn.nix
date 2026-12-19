# Simulation du jalon 2 : un serveur homelab et deux machines sur un réseau interne de VM.
#   nix build .#checks.x86_64-linux.vpn-local -L      (test automatique, mode local)
#   nix build .#checks.x86_64-linux.vpn-online -L     (mode online : Caddy + HTTPS)
#   nix run .#checks.x86_64-linux.vpn-local.driverInteractive   (pour explorer les VM)
#
# Vérifie : Headscale démarre, les machines rejoignent le VPN avec une clé de
# pré-autorisation, se joignent par leur nom MagicDNS, et SSH d'un poste n'est
# joignable que par le VPN (le serveur le garde aussi sur le réseau local).
{
  self,
  pkgs,
  lib,
  exposure ? "local",
}:
let
  common = import ./common.nix {
    inherit
      self
      pkgs
      lib
      exposure
      ;
  };
  inherit (common) machine;
in
pkgs.testers.runNixOSTest {
  name = "vabyz-vpn-${exposure}";

  # Chaque VM évalue son propre nixpkgs (les modules vabyz règlent nixpkgs.config)
  node.pkgsReadOnly = false;

  nodes = {
    server = machine "server" {
      vabyz.roles = [
        "server"
        "homelab"
      ];
    };
    peer1 = machine "peer1" { vabyz.features.vpn.enable = true; };
    peer2 = machine "peer2" {
      vabyz.features = {
        vpn.enable = true;
        ssh.enable = true;
      };
    };
  };

  testScript = ''
    start_all()

    ${common.joinVpn "[server, peer1, peer2]"}

    with subtest("Les machines se joignent par leur nom MagicDNS"):
        peer1.wait_until_succeeds("tailscale ping -c 1 peer2.vabyz", timeout=120)
        peer2.wait_until_succeeds("tailscale ping -c 1 server.vabyz", timeout=120)
        server.wait_until_succeeds("tailscale ping -c 1 peer1.vabyz", timeout=120)

    with subtest("SSH d'un poste : joignable par le VPN, fermé sur le réseau local"):
        peer2_vpn_ip = peer2.succeed("tailscale ip -4").strip()
        peer1.wait_until_succeeds(f"nc -z -w 3 {peer2_vpn_ip} 22", timeout=60)
        peer1.fail("nc -z -w 3 peer2 22")

    with subtest("SSH du serveur : reste joignable par le réseau local (secours si le VPN tombe)"):
        peer1.wait_until_succeeds("nc -z -w 3 server 22", timeout=60)

    with subtest("Redémarrage de Headscale (mise à jour par Comin) : reconnexion sans intervention"):
        # Mode local : les clients se bloquent sur le port 443 ; la surveillance (60 s dans
        # ce test) redémarre tailscaled, qui se reconnecte sur le port 80.
        # Mode online (HTTPS) : ils se reconnectent seuls.
        server.systemctl("restart headscale.service")
        for m in [server, peer1, peer2]:
            m.wait_until_succeeds("tailscale status --json | jq -e '.Self.Online == true'", timeout=300)
        peer1.wait_until_succeeds("tailscale ping -c 1 peer2.vabyz", timeout=120)
        # Mode local : c'est bien la surveillance qui a débloqué les clients
        ${lib.optionalString (
          exposure == "local"
        ) ''server.succeed("journalctl -u vabyz-vpn-watchdog | grep -q 'redémarrage de tailscaled'")''}
  '';
}
