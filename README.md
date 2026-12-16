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

[![NixOS](https://img.shields.io/badge/NixOS-25.11-informational?style=flat&logo=nixos&logoColor=CAD3F5&colorA=24273A&colorB=8aadf4)](https://nixos.org)
[![nixpkgs](https://img.shields.io/badge/nixpkgs-unstable-informational?style=flat&logo=nixos&logoColor=CAD3F5&colorA=24273A&colorB=8aadf4)](https://github.com/NixOS/nixpkgs)
[![License: MIT](https://img.shields.io/badge/License-MIT-informational?style=flat&colorA=24273A&colorB=a6da95)](LICENSE)
[![Flakes](https://img.shields.io/badge/Flakes-enabled-informational?style=flat&colorA=24273A&colorB=f5a97f)](https://nixos.wiki/wiki/Flakes)

</div>

---

## Sommaire

- [Aperçu](#-aperçu)
- [Configuration requise](#️-configuration-requise)
- [Structure du projet](#️-structure-du-projet)
- [Machines (hosts)](#-machines-hosts)
- [Environnement graphique](#-environnement-graphique)
- [Logiciels inclus](#-logiciels-inclus)
- [Installation](#-installation)
- [Commandes utiles](#-commandes-utiles)
- [Secrets (SOPS)](#-secrets-sops)
- [Inspiration](#-inspiration)
- [Licence](#-licence)

---

## ✦ Aperçu

> vabyzOS est une configuration NixOS complète basée sur **Nix Flakes** et **Home Manager**. Elle vise une expérience de bureau cohérente, reproductible et facile à déployer sur une nouvelle machine.

L'environnement s'articule autour du **compositeur Wayland Niri** avec le shell **Noctalia V5**, une gestion des secrets via **SOPS-nix**, et un ensemble d'outils de développement prêts à l'emploi.

---

## ⚙️ Configuration requise

| Composant | Minimum |
|---|---|
| **OS** | NixOS 25.11 |
| **GPU** | Nvidia (host `workstation`) |
| **Boot** | 1 Go |
| **Espace disque** | 20 Go |
| **Packages** | Stable + Unstable |

---

## 🗂️ Structure du projet

```
vabyzOS/
├── flake.nix          # Point d'entrée : nixosModules.default, nixosConfigurations, checks
├── lib/               # Lecture de hosts/<nom>/settings.nix → options vabyz.*
├── modules/           # Le module NixOS vabyzOS (toutes les options sous vabyz.*)
│   ├── default.nix    #   module racine (importe les modules tiers une seule fois)
│   ├── options.nix    #   vabyz.user, vabyz.locale, vabyz.keyboard, vabyz.roles…
│   ├── core/          #   socle commun à toutes les machines
│   ├── roles/         #   desktop, laptop, server, homelab
│   ├── hardware/      #   vabyz.hardware.cpu / gpu (microcode, NVIDIA, PRIME)
│   └── features/      #   une fonctionnalité = vabyz.features.<nom>.enable
├── hosts/             # Une machine = un dossier (détecté automatiquement par le flake)
│   │                  #   settings.nix : rôles, matériel, fonctionnalités… (généré par install.sh)
│   │                  #   hardware.nix : matériel · default.nix : réglages propres à la machine
│   ├── workstation/   # PC fixe (AMD + NVIDIA)
│   ├── laptop/        # Portable 1 (AMD + NVIDIA)
│   ├── chromebook/    # Portable 2 (Chromebook Intel)
│   ├── server/        # Homelab (Intel, sans écran)
│   └── vm/            # Machine virtuelle de test
├── home/              # Configuration Home Manager (lit les réglages via osConfig.vabyz)
├── crates/            # Workspace Cargo : briques Rust du système (vabyz-core…)
├── nix/rust.nix       # Compilation du workspace avec crane
├── secrets/           # Secrets chiffrés (SOPS, jamais en clair)
├── ssh-keys/          # Clés SSH publiques autorisées par le module ssh (une par poste)
└── install.sh         # Script d'installation automatisé
```

### Rôles et fonctionnalités

Une machine se décrit par ses **rôles** ; chaque rôle active un ensemble de fonctionnalités par défaut, et `settings.nix` en ajoute d'autres.

| Rôle | Ce qu'il apporte |
|---|---|
| `desktop` | Compositeur (Niri pour l'instant, Hyprland disponible via `vabyz.desktop.compositor`), Noctalia et son écran de connexion, polices, son PipeWire, Bluetooth, Zen, Flatpak |
| `laptop` | Économie d'énergie Wi-Fi ; suppose `desktop` |
| `server` | SSH par clé, pare-feu, pas de mise en veille |
| `homelab` | Surveillance SMART des disques ; accueillera Headscale et le contrôleur du parc (jalon 2) ; suppose `server` |

Le matériel se déclare avec `cpu` (`amd`, `intel`) et `gpu` (`nvidia`, `amd`, `intel`, `none`) : `gpu = "nvidia"` active le pilote NVIDIA tout seul.

Le flake expose aussi `nixosModules.default` : un autre flake peut importer vabyzOS et régler directement les options `vabyz.*`.

### Rust et applications

Le workspace Cargo (`crates/`) ne contient que les briques du système : types partagés (`vabyz-core`), puis les daemons, le shell et l'installateur. Les applications (Moniteur, Réglages, Fichiers) auront chacune **leur propre dépôt**, pour être utilisables sur d'autres systèmes ; elles seront importées comme inputs du flake.

```bash
nix develop          # shell avec cargo, rust-analyzer, nixd
nix flake check      # évalue toutes les machines + cargo test, clippy, fmt (aussi lancé par la CI)
```

---

## 🖥️ Machines (hosts)

Le flake expose une configuration par machine du parc :

| Host | Rôles | Matériel | Particularités |
|---|---|---|---|
| `workstation` | desktop | AMD + NVIDIA | Gaming (Steam/Lutris/Bottles), dev, virtualisation QEMU, kernel Zen |
| `laptop` | desktop, laptop | AMD + NVIDIA | PRIME à activer dans `hosts/laptop/default.nix` une fois les bus ID relevés |
| `chromebook` | desktop, laptop | Intel | Partitionnement via **disko**, correctif audio SOF, carte SD |
| `server` | server, homelab | Intel | Sans interface graphique, SSH par clé |
| `vm` | desktop | — | Guest additions QEMU / Hyper-V / VMware / Spice |

> [!WARNING]
> `laptop` et `server` ont un `hardware.nix` provisoire : lance `./install.sh` sur la machine pour générer le vrai avant le premier `nixos-rebuild`.

Pour builder un host en particulier :

```bash
sudo nixos-rebuild switch --flake .#workstation
```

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

---

## 📦 Logiciels inclus

<details>
<summary><strong>🌐 Navigateurs</strong></summary>

- `vivaldi` — Navigateur principal
- `firefox` — Navigateur secondaire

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

- `steam`, `lutris`, `bottles`, `protonplus`

</details>

<details>
<summary><strong>💻 Virtualisation</strong></summary>

- `qemu`, `quickemu`, `virt-manager`

</details>

<details>
<summary><strong>🔧 Utilitaires</strong></summary>

- `htop`, `fastfetch`, `warp`
- `tailscale`, `poppler`, `appimage`
- `seahorse`, `gnome-software`, `flathub`
- `discord`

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

### Option 2 — Manuelle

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
| `vgc` | `nh clean all` | Garbage collect du store Nix |
| `vcheck` | `nix flake check` | Valide le flake |
| `vgens` | `nh os generations` | Liste les générations du système |
| `ll` / `lt` | `eza …` | Listing détaillé / arborescence |

Tape simplement **`vhelp`** dans un terminal pour afficher la liste complète et à jour de toutes ces commandes.

Le nettoyage automatique du store est aussi programmé côté système (`nix.gc`, hebdomadaire) avec `nix.settings.auto-optimise-store` activé.

---

## 🔐 Secrets (SOPS)

Les secrets sont gérés via [SOPS-nix](https://github.com/Mic92/sops-nix) et chiffrés avec une clé Age. La configuration se trouve dans `.sops.yaml`. Seuls les fichiers chiffrés du dossier `secrets/` sont versionnés — jamais de clé ou de secret en clair dans le dépôt.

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
