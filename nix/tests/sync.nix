# Simulation du jalon 3 (Syncthing) : serveur homelab + deux machines dans le VPN.
#   nix build .#checks.x86_64-linux.sync -L
#
# Vérifie : un fichier créé dans ~/Documents d'une machine arrive sur les autres
# par le VPN, une suppression est propagée mais gardée dans .stversions, et le
# port Syncthing n'est pas joignable par le réseau local.
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };
  inherit (common) machine;

  names = [
    "server"
    "peer1"
    "peer2"
  ];

  # Clés Syncthing générées à la construction du test (jamais utilisées ailleurs)
  certs = pkgs.runCommand "vabyz-test-syncthing-certs" { nativeBuildInputs = [ pkgs.syncthing ]; } ''
    export HOME=$TMPDIR
    for n in ${lib.concatStringsSep " " names}; do
      syncthing generate --home=$out/$n > /dev/null 2>&1
      syncthing device-id --home=$out/$n > $out/$n/id
    done
  '';
  deviceId = n: lib.removeSuffix "\n" (builtins.readFile "${certs}/${n}/id");

  user = "vabyz971";
  docs = "/home/${user}/Documents";

  syncMachine =
    name: extra:
    machine name {
      imports = [ extra ];
      vabyz.sync = {
        devices = lib.genAttrs names deviceId;
        folders.documents.path = "Documents";
      };
      services.syncthing = {
        cert = "${certs}/${name}/cert.pem";
        key = "${certs}/${name}/key.pem";
      };
    };
in
pkgs.testers.runNixOSTest {
  name = "vabyz-sync";
  node.pkgsReadOnly = false;

  nodes = {
    server = syncMachine "server" {
      vabyz.roles = [
        "server"
        "homelab"
      ];
    };
    peer1 = syncMachine "peer1" {
      vabyz.features = {
        vpn.enable = true;
        syncthing.enable = true;
      };
    };
    peer2 = syncMachine "peer2" {
      vabyz.features = {
        vpn.enable = true;
        syncthing.enable = true;
      };
    };
  };

  testScript = ''
    start_all()

    ${common.joinVpn "[server, peer1, peer2]"}

    with subtest("Syncthing démarre avec la config de fleet"):
        for m in [server, peer1, peer2]:
            m.wait_for_unit("syncthing.service")
            m.wait_for_unit("syncthing-init.service")
            m.wait_until_succeeds("test -e ${docs}/.stfolder", timeout=60)

    with subtest("Un fichier créé sur peer1 arrive sur peer2 et le serveur"):
        peer1.succeed("su ${user} -c 'echo bonjour > ${docs}/hello.txt'")
        for m in [peer2, server]:
            m.wait_until_succeeds("grep -q bonjour ${docs}/hello.txt", timeout=180)

    with subtest("Une suppression est propagée et gardée dans .stversions"):
        peer2.succeed("rm ${docs}/hello.txt")
        peer1.wait_until_fails("test -e ${docs}/hello.txt", timeout=180)
        peer1.succeed("test -e ${docs}/.stversions/hello.txt")

    with subtest("Syncthing n'est pas joignable par le réseau local"):
        peer1.fail("nc -z -w 3 server 22000")
  '';
}
