<div align="center">

```
██╗   ██╗ █████╗ ██████╗ ██╗   ██╗███████╗ ██████╗ ███████╗
██║   ██║██╔══██╗██╔══██╗╚██╗ ██╔╝╚══███╔╝██╔═══██╗██╔════╝
██║   ██║███████║██████╔╝ ╚████╔╝   ███╔╝ ██║   ██║███████╗
╚██╗ ██╔╝██╔══██║██╔══██╗  ╚██╔╝   ███╔╝  ██║   ██║╚════██║
 ╚████╔╝ ██║  ██║██████╔╝   ██║   ███████╗╚██████╔╝███████║
  ╚═══╝  ╚═╝  ╚═╝╚═════╝    ╚═╝   ╚══════╝ ╚═════╝ ╚══════╝
```

**Ma configuration NixOS personnelle — reproductible, modulaire et prête à l'emploi.**

[![NixOS](https://img.shields.io/badge/NixOS-26.05-informational?style=flat&logo=nixos&logoColor=CAD3F5&colorA=24273A&colorB=8aadf4)](https://nixos.org)
[![nixpkgs](https://img.shields.io/badge/nixpkgs-stable%20%2B%20unstable-informational?style=flat&logo=nixos&logoColor=CAD3F5&colorA=24273A&colorB=8aadf4)](https://github.com/NixOS/nixpkgs)
[![License: MIT](https://img.shields.io/badge/License-MIT-informational?style=flat&colorA=24273A&colorB=a6da95)](LICENSE)
[![Flakes](https://img.shields.io/badge/Flakes-enabled-informational?style=flat&colorA=24273A&colorB=f5a97f)](https://nixos.wiki/wiki/Flakes)

</div>

---

## Sommaire

- [Aperçu](#-aperçu)
- [Configuration requise](#️-configuration-requise)
- [Structure du projet](#️-structure-du-projet)
- [Machines (hosts)](#-machines-hosts)
- [Le parc de machines](#-le-parc-de-machines)
- [Environnement graphique](#-environnement-graphique)
- [Logiciels inclus](#-logiciels-inclus)
- [Installation](#-installation)
- [Commandes utiles](#-commandes-utiles)
- [Tests et CI](#-tests-et-ci)
- [Secrets (SOPS)](#-secrets-sops)
- [Inspiration](#-inspiration)
- [Licence](#-licence)

---

## ✦ Aperçu

> vabyzOS est une configuration NixOS complète basée sur **Nix Flakes** et **Home Manager**. Elle vise une expérience de bureau cohérente, reproductible et facile à déployer sur une nouvelle machine.

L'environnement s'articule autour du **compositeur Wayland Niri** avec le shell **Noctalia V5** et le gestionnaire de fichiers **Luciole**, une gestion des secrets via **SOPS-nix**, et un ensemble d'outils de développement prêts à l'emploi.

Toutes les machines forment un **parc** relié par un VPN privé (Headscale sur le serveur) : synchronisation de fichiers, déploiement automatique depuis GitHub, surveillance, cache binaire partagé et tableau de bord, le tout sans rien exposer sur Internet.

---

## ⚙️ Configuration requise

| Composant | Minimum |
|---|---|
| **OS** | NixOS 26.05 (flakes activés) |
| **Démarrage** | UEFI, partition de boot de 500 Mo à 1 Go |
| **Espace disque** | 20 Go (32 Go conseillés) |
| **GPU** | Au choix : NVIDIA, AMD, Intel ou aucun |
| **Packages** | nixpkgs stable 26.05 + unstable pour quelques paquets |

---

## 🗂️ Structure du projet

```
vabyzOS/
├── flake.nix          # Point d'entrée : nixosModules.default, nixosConfigurations, checks
├── fleet.nix          # Réglages communs du parc : VPN, Syncthing, déploiement, clés publiques
├── lib/               # Lecture de settings.nix et fleet.nix → options vabyz.*
├── modules/           # Le module NixOS vabyzOS (toutes les options sous vabyz.*)
│   ├── default.nix    #   module racine (importe les modules tiers une seule fois)
│   ├── options.nix    #   vabyz.user, vabyz.locale, vabyz.keyboard, vabyz.roles…
│   ├── core/          #   socle commun à toutes les machines
│   ├── roles/         #   desktop, laptop, server, homelab
│   ├── hardware/      #   vabyz.hardware.cpu / gpu (microcode, NVIDIA, PRIME)
│   ├── network/       #   VPN du parc : Headscale (serveur) et Tailscale (clients)
│   └── features/      #   une fonctionnalité = vabyz.features.<nom>.enable
├── hosts/             # Une machine = un dossier (détecté automatiquement par le flake)
│   │                  #   settings.nix : rôles, matériel, fonctionnalités, disque… (généré par install.sh)
│   │                  #   facter.json ou hardware.nix : matériel · default.nix : réglages propres (facultatif)
│   ├── workstation/   # PC fixe (AMD + NVIDIA)
│   ├── laptop/        # Portable 1 (AMD + NVIDIA)
│   ├── chromebook/    # Portable 2 (Chromebook Intel)
│   ├── server/        # Homelab (Intel, sans écran)
│   └── vm/            # Machine virtuelle de test
├── home/              # Configuration Home Manager (lit les réglages via osConfig.vabyz)
├── crates/            # Workspace Cargo : vabyz-core (types), vabyz-fleetd (démon), vabyz (CLI)
├── nix/
│   ├── rust.nix       # Compilation du workspace avec crane
│   └── tests/         # Tests en machines virtuelles (VPN, Syncthing, Comin, Beszel…)
├── docs/              # Feuille de route du projet
├── .github/workflows/ # CI : nix flake check, mise à jour hebdomadaire de flake.lock
├── secrets/           # Secrets chiffrés (SOPS, jamais en clair)
├── ssh-keys/          # Clés SSH publiques autorisées par le module ssh (une par poste)
└── install.sh         # Script d'installation automatisé
```

### Rôles et fonctionnalités

Une machine se décrit par ses **rôles** ; chaque rôle active un ensemble de fonctionnalités par défaut, et `settings.nix` en ajoute d'autres.

| Rôle | Ce qu'il apporte |
|---|---|
| `desktop` | Compositeur niri, Noctalia et son écran de connexion, gestionnaire de fichiers Luciole, portails XDG, polices, son PipeWire, Bluetooth, Zen, Flatpak ; Syncthing si la machine est dans le VPN |
| `laptop` | Économie d'énergie Wi-Fi ; suppose `desktop` |
| `server` | SSH par clé, pare-feu, pas de mise en veille |
| `homelab` | Le cœur du parc : Headscale, Syncthing, hub Beszel, cache binaire harmonia, tableau de bord Homepage + Cockpit, surveillance SMART ; suppose `server` |

Sur toutes les machines, **Comin** (déploiement automatique) est actif ; dès qu'une machine a la fonctionnalité `vpn`, elle reçoit aussi l'agent de surveillance Beszel et utilise le cache du serveur.

Le matériel se déclare avec `cpu` (`amd`, `intel`) et `gpu` (`nvidia`, `amd`, `intel`, `none`) : `gpu = "nvidia"` active le pilote NVIDIA tout seul.

Le flake expose aussi `nixosModules.default` : un autre flake peut importer vabyzOS et régler directement les options `vabyz.*`.

### Rust et applications

Le workspace Cargo (`crates/`) ne contient que les briques du système : types partagés (`vabyz-core`), le démon du parc (`vabyz-fleetd`) et la CLI (`vabyz`), puis plus tard le shell et l'installateur. Les applications (Moniteur, Réglages, Fichiers) auront chacune **leur propre dépôt**, pour être utilisables sur d'autres systèmes ; elles seront importées comme inputs du flake.

```bash
nix develop          # shell avec cargo, rust-analyzer, nixd
nix flake check      # évalue toutes les machines + cargo test, clippy, fmt (aussi lancé par la CI)
```

---

## 🖥️ Machines (hosts)

Le flake expose une configuration par machine du parc :

| Host | Rôles | Matériel | Particularités |
|---|---|---|---|
| `workstation` | desktop | AMD + NVIDIA | Gaming (Steam/Lutris/Bottles), dev, Docker, QEMU, OpenRGB, kernel Zen, VPN |
| `laptop` | desktop, laptop | AMD + NVIDIA | PRIME à activer dans `hosts/laptop/default.nix` une fois les bus ID relevés |
| `chromebook` | desktop, laptop | Intel | eMMC, correctif audio SOF, dossiers personnels sur carte SD, VPN |
| `server` | server, homelab | Intel (mini PC) | Sans écran, installé avec nixos-anywhere ; héberge les services du parc |
| `vm` | desktop | — | Guest additions QEMU / Hyper-V / VMware / Spice ; lancée avec `vvm` |

> [!WARNING]
> `laptop` a encore un `hardware.nix` provisoire : lance `./install.sh` sur la machine pour générer le vrai avant le premier `nixos-rebuild`.

Pour builder un host en particulier :

```bash
sudo nixos-rebuild switch --flake .#workstation
```

---

## 🌐 Le parc de machines

Les réglages communs à toutes les machines sont dans [`fleet.nix`](fleet.nix) : domaine du VPN, adresse du serveur, dépôt à suivre, identifiants Syncthing et clés publiques des services. Ce fichier ne contient **que des informations publiques** ; les clés privées restent sur les machines.

| Service | Ce qu'il fait | Où |
|---|---|---|
| **VPN** (Headscale + Tailscale) | Relie toutes les machines ; noms en `<machine>.vabyz` | Fonctionnalité `vpn` ; serveur Headscale sur le homelab |
| **Syncthing** | Synchronise le dossier `~/Syncthing` entre les machines, uniquement par le VPN | Postes dans le VPN + serveur |
| **Comin** | Chaque machine applique toute seule les commits poussés sur `main` (toutes les 2 min) | Toutes les machines |
| **Beszel** | Surveillance (CPU, RAM, disques, SMART) de tout le parc | Agent partout, tableau de bord sur `http://server.vabyz:8090` |
| **harmonia** | Cache binaire : le serveur compile chaque nuit les systèmes du parc, les autres machines téléchargent au lieu de compiler | `http://server.vabyz:5000` |
| **Homepage + Cockpit** | Page d'accueil du parc et administration du serveur | `http://server.vabyz` et `http://server.vabyz:9090` |
| **vabyz-fleetd** | État de chaque machine (génération NixOS, déploiement, redémarrage à faire), assemblé par le serveur avec Headscale | Commande `vabyz status`, sur toute machine du VPN |

### État du parc : `vabyz status`

Exemple de sortie :

```
$ vabyz status
MACHINE      ÉTAT        VPN         NIXOS  GÉN.  COMMIT   ALLUMÉE  REMARQUE
server       ● ok        100.64.0.1  26.05  14    5fe1405  3 j
workstation  ● ok        100.64.0.2  26.05  212   5fe1405  5 h
chromebook   ● attention 100.64.0.3  26.05  9     5fe1405  2 j      redémarrage à faire
laptop       ○ hors VPN  -           -      -     -        -        pas dans le VPN

3/4 machines à jour · rapport de server
```

`vabyz status --json` donne le même rapport pour un script. C'est le premier outil Rust de vabyzOS (`crates/vabyz` et `crates/vabyz-fleetd`) ; l'app Réglages « Mes appareils » s'appuiera sur la même API.

> [!NOTE]
> Ces services ne sont joignables **que par le VPN** : leurs ports ne sont pas ouverts sur le réseau local, et SSH n'est accessible que par le VPN sur les postes (le serveur garde le SSH local pour ne jamais être injoignable).

### Ajouter une machine au VPN

Une machine installée avec `./install.sh` en mode **à distance** rejoint le VPN et Syncthing toute seule (voir [Installation](#-installation)). Pour une machine déjà installée :

1. Ajouter `"vpn"` aux fonctionnalités dans `hosts/<machine>/settings.nix`, puis appliquer.
2. Sur le serveur, créer une clé d'accès :
   ```bash
   sudo headscale users list
   sudo headscale preauthkeys create --user <ID> --expiration 1h
   ```
3. Sur la machine :
   ```bash
   sudo tailscale up --login-server http://server-vabyz.lan --hostname <machine> --auth-key <clé>
   ```
4. Pour Syncthing, ajouter l'identifiant de la machine dans `fleet.nix` :
   ```bash
   syncthing device-id --home ~/.config/syncthing
   ```

> [!TIP]
> Si un navigateur n'ouvre pas les adresses `.vabyz`, désactive son « DNS sécurisé » (DNS over HTTPS) et le passage forcé en HTTPS, puis tape l'adresse avec `http://`.

---

## 🎨 Environnement graphique

### Window Manager — Niri

Compositeur Wayland tiling minimaliste, orienté clavier.

| Dépendance | Rôle |
|---|---|
| `gpu-screen-recorder` | Enregistrement d'écran via GPU |

### Shell — Noctalia (Quickshell)

Shell graphique moderne construit avec Quickshell.

| Dépendance | Rôle |
|---|---|
| `brightnessctl` | Contrôle de la luminosité |
| `ddcutil` | Contrôle moniteur externe |
| `polkit` | Authentification graphique |
| `evolution-data-server` | Calendrier et contacts |

### Gestionnaire de fichiers — Luciole

[Luciole](https://github.com/noctalia-dev/luciole), le gestionnaire de fichiers Wayland de Noctalia, ouvert avec `Mod+E`. Il sert aussi de fenêtre « Ouvrir / Enregistrer » pour les autres applications (portail XDG), et gère la corbeille, les clés USB et les dossiers réseau (GVfs). Il est provisoire : il sera remplacé par le gestionnaire de fichiers de vabyzOS.

---

## 📦 Logiciels inclus

<details>
<summary><strong>🌐 Navigateurs</strong></summary>

- `zen-browser` — Navigateur par défaut (rôle desktop)
- `vivaldi` — Fonctionnalité `vivaldi`

</details>

<details>
<summary><strong>🛠️ Développement</strong></summary>

- `git`, `zed-editor`, `neovim`
- `python 3.15`, `nodejs 24`, `bun`
- `docker`, `docker-compose`
- `ghostty`, `zsh`

</details>

<details>
<summary><strong>🎮 Gaming</strong></summary>

- `steam` (Proton-GE), `gamescope`, `lutris`, `bottles`

</details>

<details>
<summary><strong>💻 Virtualisation</strong></summary>

- `qemu`, `quickemu`, `virt-manager`

</details>

<details>
<summary><strong>🔧 Utilitaires</strong></summary>

- `btop`, `fastfetch`, `eza`, `nh`
- `luciole` (fichiers), `appimage`, `openrgb`
- `seahorse`, `gnome-secrets`, `gnome-disk-utility`, `warp`
- `gnome-software` + Flathub

</details>

---

## 🚀 Installation

### Option 1 — Installateur interactif (NixOS déjà installé)

```bash
curl -L https://raw.githubusercontent.com/vabyz971/vabyzOS/main/install.sh | bash
# ou, depuis le dépôt cloné :
./install.sh
```

L'installateur (interface [`gum`](https://github.com/charmbracelet/gum), récupéré via nix, rien n'est installé) :

1. clone le dépôt dans `~/vabyzOS` s'il n'existe pas ;
2. détecte le matériel (portable, VM, processeur, carte graphique) ;
3. propose de **reconfigurer une machine existante** ou d'en **créer une nouvelle** à partir d'un préréglage (workstation, laptop, server, vm, minimal) ;
4. demande l'identité, la langue, le fuseau horaire, le clavier, puis les **rôles** et le matériel (CPU, GPU détectés automatiquement) ;
5. affiche les fonctionnalités en plus des rôles et les modules home-manager à cocher (la description vient de la ligne `# desc:` en tête de chaque fichier) ;
6. configure le mot de passe :
   - **sops** : même mot de passe sur toutes tes machines (clé age requise, vérifiée avant d'aller plus loin) ;
   - **local** : mot de passe propre à la machine, hash stocké dans `/var/lib/vabyzos/password.hash`, jamais dans le dépôt ;
7. écrit `hosts/<machine>/settings.nix` (+ `hardware.nix`), vérifie que la config s'évalue, puis lance `nixos-rebuild` (switch, boot, test ou rien) et propose un commit.

### Option 2 — Nouvelle machine à distance (recommandé)

Depuis une machine du parc, `./install.sh` → **« Installer une nouvelle machine à distance »**. La nouvelle machine est démarrée sur la [clé USB NixOS](https://nixos.org/download/) (mode UEFI), sur le même réseau. **Le disque choisi est entièrement effacé.**

Le script :

1. se connecte à la machine (`nixos@<ip>` ; sur la clé USB, donner d'abord un mot de passe temporaire avec `passwd`) ;
2. détecte le matériel, liste les disques (la clé USB est exclue) et propose de **chiffrer le disque** (LUKS, proposé par défaut sur les portables) ;
3. pose les mêmes questions que l'option 1 (identité, rôles, modules, mot de passe) ;
4. relève le matériel avec **nixos-facter** (`hosts/<machine>/facter.json`) et écrit `settings.nix` avec le disque (`disk`, `encryptDisk`) ;
5. prépare ses clés : clé **age** ajoutée à `.sops.yaml` (secrets rechiffrés), certificat **Syncthing** dont l'identifiant est ajouté à `fleet.nix`, clé d'accès **Headscale** à usage unique (mot de passe sudo du serveur demandé) ;
6. ajoute la machine à `fleet.nix`, fait le commit et le **pousse** (Comin déploie ce qui est sur GitHub) ;
7. demande de taper `EFFACER`, puis installe avec **nixos-anywhere** + **disko**.

Au premier démarrage, la machine rejoint le VPN, Syncthing la reconnaît, Beszel la surveille et Comin la tient à jour. Les clés privées ne passent que par un dossier temporaire, effacé à la fin.

### Option 3 — Manuelle

```bash
git clone https://github.com/vabyz971/vabyzOS ~/vabyzOS
cd ~/vabyzOS

# Copier un host existant et adapter ses réglages
cp -r hosts/vm hosts/ma-machine
$EDITOR hosts/ma-machine/settings.nix
sudo nixos-generate-config --show-hardware-config > hosts/ma-machine/hardware.nix
git add hosts/ma-machine

sudo nixos-rebuild switch --flake .#ma-machine
```

> [!NOTE]
> Le flake ne voit que les fichiers suivis par git : pense au `git add` après avoir créé une machine.

> [!IMPORTANT]
> Les utilisateurs sont entièrement gérés par la config (`users.mutableUsers = false`) : `passwd` n'a aucun effet durable. Change le mot de passe via sops ou en relançant `install.sh`.

---

## 🧰 Commandes utiles

Le shell embarque [`nh`](https://github.com/nix-community/nh) (Nix Helper) pour des rebuilds plus lisibles, ainsi qu'un jeu d'alias définis dans [`home/core/zsh/aliases.nix`](home/core/zsh/aliases.nix).

| Alias | Commande | Description |
|---|---|---|
| `vupdate` | `nh os switch` | Rebuild + switch la configuration |
| `vupgrade` | `nix flake update` + `nh os switch` | Met à jour les inputs puis rebuild |
| `vboot` | `nh os boot` | Applique au prochain redémarrage |
| `vtest` | `nh os test` | Applique sans créer de génération |
| `vgc` | `nix store gc` | Garbage collect du store Nix |
| `vcheck` | `nix flake check` | Valide le flake |
| `vgens` | `nh os info` | Liste les générations du système |
| `vvm` | `nix run …vm` | Lance la VM de test (mot de passe : `test`) |
| `ll` / `lt` | `eza …` | Listing détaillé / arborescence |

Tape simplement **`vhelp`** dans un terminal pour afficher la liste complète et à jour de toutes ces commandes.

Le nettoyage automatique est programmé côté système avec `nh clean` (garde les 7 derniers jours et au moins 3 générations), et `nix.optimise` déduplique le store.

Les mises à jour sont automatiques : chaque lundi, une action GitHub met à jour `flake.lock` et ouvre une pull request ; une fois fusionnée, **Comin** l'applique sur toutes les machines.

---

## 🧪 Tests et CI

Chaque service du parc est testé dans des **machines virtuelles NixOS** qui simulent le serveur et des postes :

| Test | Vérifie |
|---|---|
| `vpn-local`, `vpn-online` | Les machines rejoignent Headscale (puis la clé d'accès est effacée) ; SSH joignable par le VPN mais pas par le réseau local |
| `sync` | Un fichier créé sur une machine arrive sur les autres ; certificat préparé par `install.sh` |
| `comin` | Une machine applique un nouveau commit poussé sur le dépôt |
| `monitoring` | Les machines remontent dans Beszel |
| `cache` | Une machine télécharge depuis le cache du serveur |
| `dashboard` | Homepage et Cockpit répondent par le VPN, et refusent hors VPN |
| `disk` | Partitionnement standard sur un disque vierge, en clair et chiffré (LUKS) |
| `fleet` | `vabyz status` liste tout le parc depuis un poste ; machine éteinte ou jamais installée signalée |

```bash
nix flake check                                  # tout : machines, tests VM, Rust
nix build .#checks.x86_64-linux.sync -L          # un seul test
```

La CI GitHub ([`check.yml`](.github/workflows/check.yml)) lance `nix flake check` à chaque push sur `main` et à chaque pull request, avec KVM pour les tests VM. [`update-flake.yml`](.github/workflows/update-flake.yml) met à jour `flake.lock` chaque semaine (activer « Allow GitHub Actions to create and approve pull requests » dans les réglages du dépôt).

---

## 🔐 Secrets (SOPS)

Les secrets sont gérés via [SOPS-nix](https://github.com/Mic92/sops-nix) et chiffrés avec Age. Chaque machine a **sa propre clé** dans `/var/lib/sops-nix/key.txt` ; `.sops.yaml` liste les clés publiques autorisées à déchiffrer. Seuls les fichiers chiffrés du dossier `secrets/` sont versionnés — jamais de clé ou de secret en clair dans le dépôt.

Pour ajouter une machine : mettre sa clé publique (`age-keygen -y key.txt`) dans `.sops.yaml`, puis `sops updatekeys secrets/secrets.yaml`.

Les clés générées par les services (clé de signature du cache, clé du hub Beszel) restent sur le serveur ; seules leurs parties publiques sont dans `fleet.nix`.

---

## 💡 Inspiration

Ce projet s'inspire des dotfiles suivants :

- [ZaneyOS](https://gitlab.com/Zaney/zaneyos/) — by **Zaney**
- [NixOS-Hyprland](https://github.com/JaKooLit/NixOS-Hyprland) — by **JaKooLit**
- [nix-config](https://github.com/EmergentMind/nix-config) — by **EmergentMind**

---

## 📄 Licence

Distribué sous licence **MIT**. Voir [LICENSE](LICENSE) pour plus de détails.

---

<div align="center">

*Fait avec ❄️ et NixOS*

</div>
