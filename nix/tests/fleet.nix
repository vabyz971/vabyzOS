# Simulation du jalon 5 : vabyz-fleetd (agent + hub) et la commande « vabyz status ».
#   nix build .#checks.x86_64-linux.fleet -L
#
# Vérifie : depuis un poste, « vabyz status » liste toutes les machines du parc avec
# leur état (VPN, version de NixOS) ; une machine éteinte apparaît hors ligne ; une
# machine de fleet.nix jamais installée apparaît « hors VPN » ; le port de vabyz-fleetd
# n'est pas joignable par le réseau local.
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };

  fleetMachine =
    name: extra:
    common.machine name {
      imports = [ extra ];
      # « laptop » n'existe pas dans la simulation : jamais installé
      vabyz.fleet.machines = [
        "server"
        "peer1"
        "peer2"
        "laptop"
      ];
      environment.systemPackages = [ pkgs.jq ];
    };
in
pkgs.testers.runNixOSTest {
  name = "vabyz-fleet";
  node.pkgsReadOnly = false;

  nodes = {
    server = fleetMachine "server" {
      vabyz.roles = [
        "server"
        "homelab"
      ];
    };
    peer1 = fleetMachine "peer1" { vabyz.features.vpn.enable = true; };
    peer2 = fleetMachine "peer2" { vabyz.features.vpn.enable = true; };
  };

  testScript = ''
    import json

    start_all()

    ${common.joinVpn "[server, peer1, peer2]"}

    def status():
        return json.loads(peer1.succeed("vabyz status --json"))

    def machine(fleet, name):
        return next(m for m in fleet["machines"] if m["name"] == name)

    with subtest("vabyz-fleetd tourne sur toutes les machines du VPN"):
        for m in [server, peer1, peer2]:
            m.wait_for_unit("vabyz-fleetd.service")
            m.wait_for_open_port(7070)

    with subtest("Un agent sert l'état de sa machine"):
        state = json.loads(peer1.succeed("curl -sf http://peer2.vabyz:7070/v1/machine"))
        assert state["name"] == "peer2", state
        assert state["nixos_version"], state
        # Le hub n'est que sur le serveur
        peer1.fail("curl -sf http://peer2.vabyz:7070/v1/fleet")

    with subtest("vabyz status liste tout le parc depuis un poste"):
        peer1.wait_until_succeeds("vabyz status --json | jq -e '[.machines[] | select(.state != null)] | length == 3'", timeout=60)
        fleet = status()
        assert fleet["hub"] == "server", fleet
        assert [m["name"] for m in fleet["machines"]] == ["server", "peer1", "peer2", "laptop"], fleet
        for name in ["server", "peer1", "peer2"]:
            m = machine(fleet, name)
            assert m["in_vpn"] and m["online"], m
            assert m["vpn_ip"].startswith("100."), m
            assert m["state"]["name"] == name, m
        laptop = machine(fleet, "laptop")
        assert not laptop["in_vpn"] and laptop["state"] is None, laptop
        print(peer1.succeed("vabyz status"))

    with subtest("Une machine éteinte apparaît hors ligne"):
        peer2.systemctl("stop vabyz-fleetd.service")
        fleet = status()
        p2 = machine(fleet, "peer2")
        assert p2["state"] is None and p2["error"], p2
        assert p2["in_vpn"], p2
        out = peer1.succeed("vabyz status")
        assert "vabyz-fleetd ne répond pas" in out, out

    with subtest("vabyz-fleetd n'est pas joignable par le réseau local"):
        peer1.fail("nc -z -w 3 server 7070")
  '';
}
