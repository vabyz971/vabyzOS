# Simulation du jalon 3 (Beszel) : hub sur le serveur homelab, agents sur le serveur et peer1.
#   nix build .#checks.x86_64-linux.monitoring -L
#
# Vérifie : le tableau de bord est joignable par le VPN (et pas par le réseau local),
# les machines de fleet sont créées automatiquement et passent « up ».
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };
  inherit (common) machine;

  # Clé du hub générée à la construction du test (jamais utilisée ailleurs)
  hubKeys = pkgs.runCommand "vabyz-test-beszel-key" { nativeBuildInputs = [ pkgs.openssh ]; } ''
    mkdir -p $out
    ssh-keygen -q -t ed25519 -N "" -C "" -f $out/id_ed25519
  '';
  hubKey = lib.removeSuffix "\n" (builtins.readFile "${hubKeys}/id_ed25519.pub");

  monitored =
    name: extra:
    machine name {
      imports = [ extra ];
      vabyz.monitoring = {
        inherit hubKey;
        hubKeyFile = "${hubKeys}/id_ed25519";
        hosts = [
          "server"
          "peer1"
        ];
      };
      environment.systemPackages = [
        pkgs.curl
        pkgs.jq
      ];
    };

  hub = "http://server.vabyz:8090";
  user = pkgs.writeText "user.json" (
    builtins.toJSON {
      email = "admin@vabyz.test";
      password = "motdepasse-test";
    }
  );
  login = pkgs.writeText "login.json" (
    builtins.toJSON {
      identity = "admin@vabyz.test";
      password = "motdepasse-test";
    }
  );
in
pkgs.testers.runNixOSTest {
  name = "vabyz-monitoring";
  node.pkgsReadOnly = false;

  nodes = {
    server = monitored "server" {
      vabyz.roles = [
        "server"
        "homelab"
      ];
    };
    peer1 = monitored "peer1" { vabyz.features.vpn.enable = true; };
  };

  testScript = ''
    import json

    start_all()

    ${common.joinVpn "[server, peer1]"}

    with subtest("Le hub et les agents démarrent"):
        server.wait_for_unit("beszel-hub.service")
        server.wait_for_open_port(8090)
        for m in [server, peer1]:
            m.wait_for_unit("beszel-agent.service")

    with subtest("Tableau de bord : joignable par le VPN, fermé sur le réseau local"):
        peer1.wait_until_succeeds("curl -sf ${hub}/api/health", timeout=60)
        peer1.fail("curl -sf --max-time 3 http://server:8090/api/health")

    with subtest("Création du compte et connexion"):
        peer1.succeed("curl -sf --json @${user} ${hub}/api/beszel/create-user")
        auth = json.loads(peer1.succeed("curl -sf --json @${login} ${hub}/api/collections/users/auth-with-password"))
        token = auth["token"]

    with subtest("Les machines de fleet sont créées et passent « up »"):
        systems = f"curl -sf -H 'Authorization: {token}' ${hub}/api/collections/systems/records"
        peer1.wait_until_succeeds(
            systems + " | jq -e '[.items[] | select(.status == \"up\")] | length == 2'",
            timeout=180,
        )
        print(peer1.succeed(systems + " | jq -c '.items[] | {name, host, status}'"))
  '';
}
