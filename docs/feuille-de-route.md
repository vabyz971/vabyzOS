# Feuille de route révisée : assembler d'abord, réécrire ensuite

*Section à ajouter au document de conception de vabyzOS (16 décembre 2026). Elle remplace l'ordre des jalons. La vision, les principes et l'architecture ne changent pas.*

## Pourquoi réviser l'ordre

La première feuille de route faisait passer le Moniteur puis le shell avant le reste. Or, presque toutes les fonctions visées existent déjà en open source. Le jalon 2 l'a montré : le réseau du parc a été obtenu sans réécrire une seule brique, en assemblant Headscale, Tailscale et Caddy avec environ 200 lignes de Nix.

Le principe « réutiliser avant de réécrire » est donc appliqué jusqu'au bout. **vabyzOS devient d'abord un parc complet construit à partir de logiciels existants.** Une brique maison ne remplace une brique existante que si elle remplit au moins une de ces trois conditions :

1. **Il manque une fonction de parc.** L'outil existant ne voit que la machine locale, alors qu'il faudrait voir toutes les machines.
2. **L'automatisation est bloquée.** L'outil empêche une installation ou un enrôlement sans intervention manuelle.
3. **Il n'existe rien.** Par exemple, des Réglages capables d'écrire `settings.nix` puis d'appliquer la configuration.

Le style visuel seul ne suffit pas à justifier une réécriture. Les jetons de couleur de matugen s'appliquent déjà aux outils existants.

## Les jalons

| Jalon | Contenu | Critère de fin | État |
|---|---|---|---|
| **1. Socle Nix** | Modules `vabyz.*`, rôles, matériel, fonctionnalités ; VM de test (`vvm`) | Toutes les machines s'évaluent ; tu vis sur vabyzOS | ✅ Fait |
| **2. Réseau du parc** | Headscale sur le homelab, Tailscale partout, MagicDNS, pare-feu limité à `tailscale0`, mode `local` ou `online` dans `fleet.nix` | Toutes les machines se joignent par leur nom (`laptop.vabyz`), SSH seulement par le VPN | ✅ En service : serveur (mini PC), PC et Chromebook dans le VPN (mode `local`) |
| **3. Parc assemblé** | Briques existantes, toutes limitées au VPN (détail ci-dessous) | Un commit poussé s'applique sur toutes les machines ; un fichier se synchronise ; une notification du téléphone arrive sur le PC | ✅ En service (Syncthing, Comin, Beszel, harmonia, tableau de bord) ; KDE Connect en attente |
| **4. Installation automatique** | nixos-anywhere + disko + nixos-facter ; `install.sh` propose le rôle, remplit `fleet.nix` (local ou online, fournisseur DNS) et enrôle la machine dans le VPN | Une nouvelle machine rejoint le parc sans édition manuelle, à part une confirmation | 🧪 Écrit et simulé en VM (`checks.disk`, clé VPN, certificat Syncthing) ; premier essai réel : le laptop |
| **5. Premier outil Rust** | CLI `vabyz` et un `vabyz-fleetd` minimal : état du parc à partir des API de Headscale, Beszel et Comin | `vabyz status` liste toutes les machines, leur génération NixOS et leur état | 🧪 Simulé en VM (`checks.fleet`) ; Beszel pas encore interrogé (son API demande un compte) |
| **6. Réglages « Mes appareils »** | Première app graphique (iced) : voir le parc, mettre à jour, revenir à une génération précédente, enrôler une machine ; écriture de `settings.nix` | Une option changée dans l'app est appliquée par `nixos-rebuild` | À faire |
| **7. v0.1 publique** | Image ISO, documentation, site `vabyzos.com`, dons | Une autre personne installe vabyzOS en suivant la documentation | À faire |

**Ensuite, des remplacements choisis**, chacun seulement si l'une des trois conditions est remplie :
- **Shell** (`vabyz-shell`, sur niri) : si Noctalia limite l'intégration du parc ;
- **Moniteur natif** : si l'interface web de Beszel ne suffit plus ;
- **Fichiers** : si la barre latérale « machines du parc » ne peut pas être obtenue autrement ;
- **vabyzOS sur téléphone** : la phase expérimentale du chapitre Mobile.

## Détail du jalon 3 : le parc assemblé

| Fonction | Brique existante | Remplacement prévu |
|---|---|---|
| Fichiers partout | **Syncthing** entre les machines ; partages SMB/NFS du Synology par le VPN | Aucun — ✅ Syncthing simulé en VM (`checks.sync`) |
| Continuité (presse-papiers, notifications, envoi de fichiers) | **KDE Connect** / GSConnect, limité à `tailscale0` | Aucun — ⏸️ en attente |
| Téléphone compagnon | Tailscale, Syncthing et KDE Connect sur Android ou iOS | Aucun (phase « compagnon » du chapitre Mobile, avancée ici) |
| Déploiement | **Comin** : chaque machine tire sa configuration du dépôt Git | `vabyz-fleetd` le pilotera (jalon 5) — ✅ Comin simulé en VM (`checks.comin`) |
| Cache binaire | **harmonia** sur le homelab | Aucun — ✅ harmonia simulé en VM (`checks.cache`) |
| Surveillance du parc | **Beszel** : un hub sur le homelab, un agent par machine | Moniteur natif, plus tard et seulement si nécessaire — ✅ Beszel simulé en VM (`checks.monitoring`) |
| Tableau de bord du serveur (« façon ZimaOS ») | **Cockpit** + **Homepage**, joignables seulement par le VPN | Interface servie par `vabyz-fleetd` — ✅ simulé en VM (`checks.dashboard`) |
| Shell | **Noctalia** (déjà en place), couleurs matugen | `vabyz-shell`, plus tard et seulement si nécessaire |

## Ce que change cette révision

| | Feuille de route initiale | Feuille de route révisée |
|---|---|---|
| Premier code Rust | Moniteur (jalon 3), puis shell (jalon 4) | CLI `vabyz` (jalon 5), à partir des API existantes |
| Première app graphique | Moniteur | Réglages « Mes appareils », là où rien n'existe |
| Parc utilisable au quotidien | Après les apps (jalon 5) | Dès le jalon 3 |
| Téléphone compagnon | Après la v0.1 | Jalon 3 |
| v0.1 publique | Jalon 6 | Jalon 7, avec un parc complet et une installation automatique |

L'apprentissage de Rust se fait toujours sur un périmètre modeste : une CLI qui interroge des API, avant toute interface graphique. Mais ce premier code répond maintenant à un vrai manque, au lieu de refaire un moniteur qui existe déjà.

## Décisions prises

- **Compositeur : niri.** vabyzOS reste sur niri (décembre 2026). Hyprland n'est plus prévu, y compris pour un futur `vabyz-shell`.
- **Installation (jalon 4) :** lancée depuis une machine du parc vers une machine démarrée sur la clé USB NixOS (pas d'ISO vabyzOS avant le jalon 7). Chiffrement LUKS au choix par machine (proposé sur les portables). Le mode `online` et les fournisseurs DNS sont repoussés : le parc reste en mode `local` pour l'instant.

## Décisions à revoir

- **Beszel ou Netdata :** Beszel est plus léger et conçu pour plusieurs machines ; Netdata est plus complet mais plus lourd. À confirmer en VM au jalon 3.
- **Comin ou déploiement poussé (colmena, deploy-rs) :** Comin, où chaque machine tire sa configuration, convient mieux à des portables souvent éteints. Un déploiement poussé convient mieux pour tout mettre à jour d'un coup. Les deux peuvent coexister.
