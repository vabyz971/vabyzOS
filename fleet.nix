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

      # local  : IP (ou nom) du serveur sur le réseau local. Ici le nom que le modem
      #          enregistre tout seul pour chaque appareil (<hostName>.lan) : il suit l'IP.
      # online : domaine public, ex : "hs.vabyzos.com"
      address = "server-vabyz.lan";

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

  # Machines du parc (noms dans hosts/) : surveillées par Beszel et construites
  # par le serveur pour le cache binaire
  machines = [
    "server"
    "workstation"
    "chromebook"
    "laptop"
  ];

  # Surveillance du parc (Beszel) : tableau de bord sur http://server.vabyz:8090 (VPN)
  monitoring = {
    # Clé publique du hub, à remplir après le premier démarrage du serveur :
    #   sudo ssh-keygen -y -f /var/lib/beszel-hub/beszel_data/id_ed25519
    # Vide : les agents ne sont pas lancés.
    hubKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFyQHeUR31Jjx4zYc0LTHyU1GwX9w3P1zTrlHczPaO2v";
  };

  # Cache binaire (harmonia) sur le serveur : http://server.vabyz:5000 (VPN).
  # Les machines du VPN y téléchargent ce que le serveur a déjà construit.
  cache = {
    # Clé publique du cache, à remplir après le premier démarrage du serveur :
    #   cat /var/lib/vabyz-cache/cache-key.pub
    # Vide : les machines n'utilisent pas encore le cache.
    publicKey = "server.vabyz-1:gpvqD8HUv14bkOwU1OiVPjRab9IbbIbLnhN1Uf7IoJs=";
  };

  # Synchronisation de dossiers (Syncthing, par le VPN uniquement)
  sync = {
    # Identifiant Syncthing de chaque machine. Pour l'obtenir, sur la machine :
    #   syncthing device-id --home ~/.config/syncthing
    #   (si syncthing n'est pas dans le PATH : nix run nixpkgs#syncthing -- device-id --home ~/.config/syncthing)
    # Une machine laissée vide est ignorée.
    devices = {
      workstation = "RDG5NBA-PMAB5U7-EUJZ7TO-C4DWEWJ-XC4U5NS-KOB4SCQ-OVZWC2L-AVJKTAH";
      chromebook = "FJGYYVA-HNKBT62-DLD3VNA-7M2N2JT-SEDSZPH-B3UVZQC-64ECA5Q-NWVAOA7";
      laptop = "";
      server = "IX4ABVA-DVFYMCK-IHGOT4N-MNNWTTA-OAXEUD6-53CNNDX-CU7ZHS7-2DKJNQZ";
    };

    # Dossiers partagés (chemin relatif au dossier personnel).
    # devices = [ ... ] pour limiter un dossier à certaines machines.
    folders = {
      syncthing.path = "Syncthing";
    };
  };
}
