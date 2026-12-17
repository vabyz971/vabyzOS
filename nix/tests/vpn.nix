# Simulation du jalon 2 : un serveur homelab et deux machines sur un réseau interne de VM.
#   nix build .#checks.x86_64-linux.vpn-local -L      (test automatique, mode local)
#   nix build .#checks.x86_64-linux.vpn-online -L     (mode online : Caddy + HTTPS)
#   nix run .#checks.x86_64-linux.vpn-local.driverInteractive   (pour explorer les VM)
#
# Vérifie : Headscale démarre, les machines rejoignent le VPN avec une clé de
# pré-autorisation, se joignent par leur nom MagicDNS, et SSH n'est joignable
# que par le VPN (jamais par le réseau local).
{
  self,
  pkgs,
  lib,
  exposure ? "local",
}:
let
  online = exposure == "online";

  # Certificat auto-signé pour le mode online (remplace Let's Encrypt dans la simulation)
  tlsCert = pkgs.runCommand "vabyz-test-cert" { nativeBuildInputs = [ pkgs.openssl ]; } ''
    mkdir -p $out
    openssl req -x509 -newkey rsa:2048 -sha256 -days 365 -nodes \
      -out $out/cert.pem -keyout $out/key.pem \
      -subj '/CN=server' -addext 'subjectAltName=DNS:server'
  '';

  authKeyFile = "/run/vabyz-authkey";

  machine =
    name: extra:
    { lib, pkgs, ... }:
    {
      imports = [
        self.nixosModules.default
        extra
      ];
      vabyz = {
        host.name = name;
        # Pas de clé age dans les VM de test
        user.passwordMode = "local";
        network = {
          baseDomain = "vabyz";
          inherit authKeyFile;
          homelab = {
            inherit exposure;
            address = "server"; # nom de la VM serveur sur le réseau interne
          }
          // lib.optionalAttrs online {
            tls = {
              certFile = "${tlsCert}/cert.pem";
              keyFile = "${tlsCert}/key.pem";
            };
          };
        };
      };
      security.pki.certificateFiles = lib.optional online "${tlsCert}/cert.pem";
      system.autoUpgrade.enable = lib.mkForce false;
      environment.systemPackages = [ pkgs.netcat ];
      virtualisation.memorySize = 2048;
    };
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
    peer2 = machine "peer2" { vabyz.features.vpn.enable = true; };
  };

  testScript = ''
    start_all()

    with subtest("Headscale démarre sur le serveur"):
        server.wait_for_unit("headscale.service")
        server.wait_for_open_port(${if online then "443" else "80"})

    with subtest("Création de l'utilisateur et de la clé de pré-autorisation"):
        server.succeed("headscale users create vabyz")
        key = server.succeed("headscale preauthkeys -u 1 create --reusable --expiration 1h").strip()

    with subtest("Les trois machines rejoignent le VPN"):
        for m in [server, peer1, peer2]:
            m.succeed(f"echo '{key}' > ${authKeyFile}")
            m.systemctl("restart tailscaled-autoconnect.service")
        for m in [server, peer1, peer2]:
            m.wait_until_succeeds("tailscale status --peers=false | grep -q '100\\.'", timeout=120)

    with subtest("Les machines se joignent par leur nom MagicDNS"):
        peer1.wait_until_succeeds("tailscale ping -c 1 peer2.vabyz", timeout=120)
        peer2.wait_until_succeeds("tailscale ping -c 1 server.vabyz", timeout=120)
        server.wait_until_succeeds("tailscale ping -c 1 peer1.vabyz", timeout=120)

    with subtest("SSH du serveur : joignable par le VPN, fermé sur le réseau local"):
        server_vpn_ip = server.succeed("tailscale ip -4").strip()
        peer1.wait_until_succeeds(f"nc -z -w 3 {server_vpn_ip} 22", timeout=60)
        peer1.fail("nc -z -w 3 server 22")
  '';
}
