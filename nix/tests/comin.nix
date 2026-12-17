# Simulation du jalon 3 (Comin) : une machine applique seule le commit poussé sur un dépôt Git.
#   nix build .#checks.x86_64-linux.comin -L
#
# Le serveur héberge un dépôt Git (git daemon). peer1 le suit avec Comin.
# Les VM n'ont pas Internet : le dépôt contient un flake minimal qui désigne une
# configuration « peer1 v2 » déjà construite (le nœud peer1v2, jamais démarré),
# copiée à l'avance dans le store de peer1. Comin l'évalue, la « construit »
# (rien à faire) et l'applique : /etc/vabyz-deployed apparaît.
{
  self,
  pkgs,
  lib,
}:
let
  common = import ./common.nix { inherit self pkgs lib; };
  inherit (common) machine;

  peer =
    version:
    machine "peer1" {
      vabyz.features.comin.enable = lib.mkForce true;
      vabyz.deploy.url = "git://server/vabyzos.git";
      # Pas de chargeur de démarrage dans les VM de test : appliquer sans l'installer
      services.comin.remotes = lib.mkForce [
        {
          name = "origin";
          url = "git://server/vabyzos.git";
          branches.main.operation = "test";
          poller.period = 5;
        }
      ];
      # Les VM de test n'ont pas switch-to-configuration par défaut
      system.switch.enable = true;
      environment.etc."vabyz-deployed" = lib.mkIf (version == "v2") { text = "v2\n"; };
    };
in
pkgs.testers.runNixOSTest {
  name = "vabyz-comin";
  node.pkgsReadOnly = false;

  nodes = {
    server = machine "server" {
      environment.systemPackages = [ pkgs.git ];
      networking.firewall.allowedTCPPorts = [ 9418 ];
    };

    peer1 =
      { nodes, pkgs, ... }:
      {
        imports = [ (peer "v1") ];
        # La version suivante et ses .drv sont déjà dans le store (pas de construction dans la VM)
        system.extraDependencies = [
          nodes.peer1v2.system.build.toplevel
          (pkgs.writeText "peer1v2-drv" nodes.peer1v2.system.build.toplevel.drvPath)
        ];
      };

    # Configuration cible du déploiement (jamais démarrée)
    peer1v2 = peer "v2";
  };

  testScript =
    { nodes, ... }:
    let
      target = nodes.peer1v2.system.build.toplevel;
      flake = pkgs.writeText "flake.nix" ''
        {
          outputs = _: {
            nixosConfigurations.peer1.config.services.comin.machineId = null;
            nixosConfigurations.peer1.config.system.build.toplevel = rec {
              type = "derivation";
              name = "${target.name}";
              drvPath = "${builtins.unsafeDiscardStringContext target.drvPath}";
              outPath = "${builtins.unsafeDiscardStringContext target.outPath}";
              outputName = "out";
              outputs = [ "out" ];
              out = { inherit type name drvPath outPath; };
            };
          };
        }
      '';
    in
    ''
      server.start()
      peer1.start()

      with subtest("Le serveur publie un dépôt Git"):
          server.wait_for_unit("multi-user.target")
          server.succeed(
              "mkdir -p /srv/git /tmp/work",
              "git init -q --bare -b main /srv/git/vabyzos.git",
              "cp ${flake} /tmp/work/flake.nix",
              "cd /tmp/work && git init -q -b main && git add flake.nix"
              " && git -c user.name=test -c user.email=test@vabyz commit -q -m v2"
              " && git push -q /srv/git/vabyzos.git main",
              "systemd-run --unit git-daemon git daemon --export-all --base-path=/srv/git --reuseaddr",
          )
          server.wait_for_open_port(9418)

      with subtest("peer1 n'a pas encore la version v2"):
          peer1.wait_for_unit("comin.service")
          peer1.fail("test -e /etc/vabyz-deployed")

      with subtest("Comin récupère le commit et l'applique"):
          peer1.wait_until_succeeds("grep -q v2 /etc/vabyz-deployed", timeout=300)
          peer1.wait_until_succeeds("readlink -f /run/current-system | grep -q ${target}", timeout=120)
          print(peer1.succeed("comin status"))
    '';
}
