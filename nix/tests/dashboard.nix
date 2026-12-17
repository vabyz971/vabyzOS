# Simulation du jalon 3 (tableau de bord du serveur) : Homepage et Cockpit sur le homelab.
#   nix build .#checks.x86_64-linux.dashboard -L
#
# Vérifie : la page d'accueil répond sur http://server.vabyz par le VPN et liste les
# services du parc, Cockpit accepte la connexion de l'utilisateur, rien n'est joignable
# par le réseau local (même en se faisant passer pour server.vabyz), et la clé du cache
# binaire est générée au premier démarrage.
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };
  inherit (common) machine;
  user = "vabyz971";
in
pkgs.testers.runNixOSTest {
  name = "vabyz-dashboard";
  node.pkgsReadOnly = false;

  nodes = {
    server = machine "server" {
      vabyz.roles = [
        "server"
        "homelab"
      ];
      # Mot de passe connu pour la connexion à Cockpit
      users.users.${user} = {
        hashedPasswordFile = lib.mkForce null;
        password = "test";
      };
      virtualisation.memorySize = lib.mkForce 3072;
    };
    peer1 = machine "peer1" {
      vabyz.features.vpn.enable = true;
      environment.systemPackages = [
        pkgs.curl
        pkgs.jq
      ];
    };
  };

  testScript = ''
    start_all()

    ${common.joinVpn "[server, peer1]"}

    with subtest("Homepage répond sur http://server.vabyz par le VPN"):
        server.wait_for_unit("homepage-dashboard.service")
        server.wait_for_unit("caddy.service")
        peer1.wait_until_succeeds("curl -sf http://server.vabyz/ | grep -q 'vabyzOS'", timeout=120)

    with subtest("Homepage liste les services du parc"):
        services = peer1.succeed("curl -sf http://server.vabyz/api/services | jq -r '.[].services[].name'")
        print(services)
        for name in ["Surveillance", "Cache binaire", "Administration"]:
            assert name in services, f"{name} absent de Homepage"

    with subtest("Cockpit accepte la connexion de l'utilisateur par le VPN"):
        server.wait_for_unit("cockpit.socket")
        peer1.wait_until_succeeds("curl -sf http://server.vabyz:9090/ | grep -qi cockpit", timeout=60)
        peer1.succeed("curl -sf -u ${user}:test http://server.vabyz:9090/cockpit/login")
        peer1.fail("curl -sf -u ${user}:mauvais http://server.vabyz:9090/cockpit/login")

    with subtest("Rien n'est joignable par le réseau local"):
        peer1.fail("curl -sf --max-time 3 -H 'Host: server.vabyz' http://server/")
        peer1.fail("curl -sf --max-time 3 http://server:8082/")
        peer1.fail("curl -sf --max-time 3 http://server:9090/")

    with subtest("La clé du cache binaire est générée au premier démarrage"):
        server.wait_for_unit("vabyz-cache-key.service")
        server.succeed("grep -q '^server.vabyz-1:' /var/lib/vabyz-cache/cache-key.pub")
        server.succeed("test $(stat -c %a /var/lib/vabyz-cache/cache-key) = 600")
        peer1.wait_until_succeeds("curl -sf http://server.vabyz:5000/nix-cache-info", timeout=60)
  '';
}
