# Réglages communs à tout le parc (toutes les machines de hosts/).
# Lu par lib/default.nix et appliqué aux options vabyz.network.* de chaque machine.
# Plus tard, install.sh remplira ce fichier (mode local/online, fournisseur DNS...).
{
  network = {
    # Noms MagicDNS des machines dans le VPN : <machine>.vabyz (ex : laptop.vabyz)
    baseDomain = "vabyz";

    homelab = {
      # Machine du flake qui héberge Headscale (rôle homelab)
      host = "server";

      # "local"  : VPN joignable seulement à la maison, aucun port ouvert sur la box
      # "online" : VPN joignable depuis Internet (domaine + ports 443/TCP et 3478/UDP)
      exposure = "local";

      # local  : IP (ou nom) du serveur sur le réseau local
      # online : domaine public, ex : "hs.vabyzos.com"
      address = "server-vabyz";

      # DNS dynamique (online uniquement) : "none" ou "cloudflare"
      dns.provider = "none";
    };
  };

  # Déploiement automatique (Comin) : chaque machine suit ce dépôt et applique
  # les nouveaux commits de la branche. Pour essayer un changement sur une seule
  # machine, pousser sur la branche testing-<machine> (ex : testing-chromebook).
  deploy = {
    url = "https://github.com/vabyz971/vabyzOS.git";
    branch = "main";
  };

  # Surveillance du parc (Beszel) : tableau de bord sur http://server.vabyz:8090 (VPN)
  monitoring = {
    # Machines affichées dans le tableau de bord
    hosts = [
      "server"
      "workstation"
      "chromebook"
      "laptop"
    ];
    # Clé publique du hub, à remplir après le premier démarrage du serveur :
    #   sudo ssh-keygen -y -f /var/lib/beszel-hub/beszel_data/id_ed25519
    # Vide : les agents ne sont pas lancés.
    hubKey = "";
  };

  # Synchronisation de dossiers (Syncthing, par le VPN uniquement)
  sync = {
    # Identifiant Syncthing de chaque machine. Pour l'obtenir, sur la machine :
    #   syncthing device-id -C ~/.config/syncthing
    # Une machine laissée vide est ignorée.
    devices = {
      workstation = "";
      chromebook = "";
      laptop = "";
      server = "";
    };

    # Dossiers partagés (chemin relatif au dossier personnel).
    # devices = [ ... ] pour limiter un dossier à certaines machines.
    folders = {
      documents.path = "Documents";
    };
  };
}
