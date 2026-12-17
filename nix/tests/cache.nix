# Simulation du jalon 3 (cache binaire harmonia) : le serveur sert son /nix/store par le VPN.
#   nix build .#checks.x86_64-linux.cache -L
#
# Vérifie : un chemin qui n'existe que sur le serveur est téléchargé par peer1 depuis le
# cache (signature vérifiée avec la clé de fleet), et le cache n'est pas joignable par le
# réseau local.
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };
  inherit (common) machine;

  # Clé de signature générée à la construction du test (jamais utilisée ailleurs)
  keys = pkgs.runCommand "vabyz-test-cache-key" { nativeBuildInputs = [ pkgs.nix ]; } ''
    export HOME=$TMPDIR
    mkdir -p $out
    nix --extra-experimental-features nix-command key generate-secret --key-name server.vabyz-1 > $out/secret
    nix --extra-experimental-features nix-command key convert-secret-to-public < $out/secret > $out/public
  '';

  cached =
    name: extra:
    machine name {
      imports = [ extra ];
      vabyz.cache = {
        publicKey = builtins.readFile "${keys}/public";
        secretKeyFile = "${keys}/secret";
        # Pas d'Internet dans les VM : pas de construction des systèmes du parc
        warm = false;
      };
      environment.systemPackages = [ pkgs.curl ];
    };
in
pkgs.testers.runNixOSTest {
  name = "vabyz-cache";
  node.pkgsReadOnly = false;

  nodes = {
    server = cached "server" {
      vabyz.roles = [
        "server"
        "homelab"
      ];
    };
    peer1 = cached "peer1" {
      vabyz.features.vpn.enable = true;
      # Pas d'Internet : retirer les caches publics (et cachix) pour ne pas attendre leurs délais
      nix.settings.substituters = lib.mkForce [ ];
      nix.settings.extra-substituters = lib.mkForce [ "http://server.vabyz:5000?priority=30" ];
    };
  };

  testScript = ''
    start_all()

    ${common.joinVpn "[server, peer1]"}

    with subtest("harmonia démarre sur le serveur"):
        server.wait_for_unit("harmonia.socket")
        peer1.wait_until_succeeds("curl -sf http://server.vabyz:5000/nix-cache-info | grep -q 'Priority: 30'", timeout=60)

    with subtest("Le cache n'est pas joignable par le réseau local"):
        peer1.fail("curl -sf --max-time 3 http://server:5000/nix-cache-info")

    with subtest("peer1 télécharge un chemin construit sur le serveur"):
        server.succeed("echo 'construit sur le serveur' > /tmp/vabyz-cache-test")
        path = server.succeed("nix --extra-experimental-features nix-command store add-file /tmp/vabyz-cache-test").strip()
        peer1.fail(f"test -e {path}")
        peer1.succeed(f"nix-store --realise {path}")
        peer1.succeed(f"grep -q 'construit sur le serveur' {path}")
  '';
}
