# Éléments partagés par les simulations du parc (nix/tests/*.nix) :
# une machine vabyzOS de test, et le script qui fait rejoindre le VPN.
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
in
{
  inherit online authKeyFile;

  # Machine de test : modules vabyz, VPN pointant sur la VM « server »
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
          # Surveillance du VPN plus rapide que sur le parc (120 s) pour le test
          watchdogSeconds = 60;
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
      # Pas de déploiement depuis GitHub dans les VM de test (le test comin le réactive)
      vabyz.features.comin.enable = lib.mkOverride 900 false;
      environment.systemPackages = [
        pkgs.netcat
        pkgs.jq
      ];
      virtualisation.memorySize = 2048;
    };

  # Script Python : Headscale prêt, clé de pré-autorisation, toutes les machines dans le VPN.
  # `machines` : noms Python des nœuds, ex. "[server, peer1, peer2]".
  joinVpn = machines: ''
    with subtest("Headscale démarre sur le serveur"):
        server.wait_for_unit("headscale.service")
        server.wait_for_open_port(${if online then "443" else "80"})

    with subtest("Création de l'utilisateur et de la clé de pré-autorisation"):
        server.succeed("headscale users create vabyz")
        key = server.succeed("headscale preauthkeys -u 1 create --reusable --expiration 1h").strip()

    with subtest("Les machines rejoignent le VPN"):
        for m in ${machines}:
            m.succeed(f"echo '{key}' > ${authKeyFile}")
            m.systemctl("restart tailscaled-autoconnect.service")
        for m in ${machines}:
            m.wait_until_succeeds("tailscale status --peers=false | grep -q '100\\.'", timeout=120)

    with subtest("La clé d'accès est effacée une fois la machine dans le VPN"):
        for m in ${machines}:
            m.wait_until_fails("test -e ${authKeyFile}", timeout=30)
  '';
}
