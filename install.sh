#!/usr/bin/env bash
# ==============================================================================
# vabyzOS — installateur interactif
# Deux modes :
# - cette machine : applique la config sur un NixOS DÉJÀ installé (crée ou
#   reconfigure hosts/<nom>/settings.nix, puis lance nixos-rebuild) ;
# - à distance : installe une nouvelle machine démarrée sur la clé USB NixOS
#   (nixos-facter + disko + nixos-anywhere). Le disque choisi est effacé. Le script
#   prépare ses clés (sops, Syncthing, VPN), l'ajoute à fleet.nix, pousse le commit,
#   puis l'installe : elle rejoint le parc dès son premier démarrage.
# ==============================================================================
# shellcheck disable=SC2034  # PRESET_* sont lus via ${!var} dans load_defaults
set -euo pipefail

REPO_URL="https://github.com/vabyz971/vabyzOS"
NIX=(nix --extra-experimental-features "nix-command flakes")
export NIX_CONFIG="experimental-features = nix-command flakes"

SOPS_KEY="/var/lib/sops-nix/key.txt"
LOCAL_HASH="/var/lib/vabyzos/password.hash"

# Préréglages proposés pour une nouvelle machine : rôles (modules/roles/) et
# fonctionnalités en plus de celles des rôles (modules/features/).
# Le rôle desktop apporte déjà : fonts gnome-app pkgs-store zen-browser noctalia noctalia-greeter niri luciole.
ROLES_workstation="desktop"
PRESET_workstation="zen-kernel appimage vivaldi development docker game qemu openrgb vpn"
ROLES_laptop="desktop laptop"
PRESET_laptop=""
ROLES_server="server"
PRESET_server=""
ROLES_vm="desktop"
PRESET_vm="appimage vivaldi vm-guest"
ROLES_minimal="desktop"
PRESET_minimal=""
ALL_ROLES="desktop laptop server homelab"

# ==================== Outils ====================

die() {
    if command -v gum >/dev/null; then
        gum style --foreground 196 "✖ $*" >&2
    else
        echo "✖ $*" >&2
    fi
    exit 1
}
ok() { gum style --foreground 46 "✔ $*"; }
info() { gum style --foreground 51 "ℹ $*"; }
warn() { gum style --foreground 226 "⚠ $*"; }
step() {
    echo
    gum style --bold --foreground 201 "▶ $*"
}

# Récupère les outils via nix (rien n'est installé sur le système)
load_tools() {
    echo "Préparation des outils (gum, jq, git, sops, age, mkpasswd, awk)..."
    local paths p
    paths=$("${NIX[@]}" build --no-link --print-out-paths \
        nixpkgs#gum nixpkgs#jq nixpkgs#git nixpkgs#sops nixpkgs#age nixpkgs#mkpasswd \
        nixpkgs#gawk) ||
        die "Impossible de récupérer les outils avec nix (connexion internet ?)"
    for p in $paths; do
        [ -d "$p/bin" ] && PATH="$p/bin:$PATH"
    done
    export PATH
}

# Refuse les caractères qui casseraient le fichier Nix généré
valid_str() { [[ "$1" != *'"'* && "$1" != *'\'* && "$1" != *'$'* ]]; }

# ask <variable> <question> <valeur par défaut> [regex]
ask() {
    local __var=$1 question=$2 default=$3 regex=${4:-} answer
    while true; do
        answer=$(gum input --header "$question" --value "$default" --char-limit 200) || exit 1
        if ! valid_str "$answer"; then
            warn "Caractères interdits : \" \\ \$"
        elif [ -n "$regex" ] && ! [[ "$answer" =~ $regex ]]; then
            warn "Valeur invalide."
        else
            break
        fi
    done
    printf -v "$__var" '%s' "$answer"
}

in_list() { [[ " $2 " == *" $1 "* ]]; }

# ==================== Dépôt ====================

locate_repo() {
    local script_dir
    script_dir=$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" 2>/dev/null && pwd || true)
    if [ -n "$script_dir" ] && [ -f "$script_dir/flake.nix" ] && [ -d "$script_dir/hosts" ]; then
        CONFIG_DIR=$script_dir
    else
        CONFIG_DIR="$HOME/vabyzOS"
    fi

    if [ ! -f "$CONFIG_DIR/flake.nix" ]; then
        gum confirm "Dépôt introuvable. Cloner $REPO_URL dans $CONFIG_DIR ?" || exit 0
        git clone "$REPO_URL" "$CONFIG_DIR"
    fi
    cd "$CONFIG_DIR"
    ok "Dépôt : $CONFIG_DIR"
}

# ==================== Détection matérielle ====================

# Affiche le matériel sous forme CLE=valeur. Autonome (pas de gum) : exécuté aussi
# sur la machine distante par ssh (voir remote_detect).
detect_raw() {
    local laptop=false virt cpu=other gpu=none dev vendor uefi=false
    compgen -G "/sys/class/power_supply/BAT*" >/dev/null && laptop=true
    virt=$(systemd-detect-virt 2>/dev/null || true)
    [ "$virt" = "none" ] && virt=""
    grep -q AuthenticAMD /proc/cpuinfo 2>/dev/null && cpu=amd
    grep -q GenuineIntel /proc/cpuinfo 2>/dev/null && cpu=intel
    # Carte graphique (classe PCI 0x03xxxx = affichage). NVIDIA l'emporte sur l'intégré.
    for dev in /sys/bus/pci/devices/*; do
        [[ "$(cat "$dev/class" 2>/dev/null)" == 0x03* ]] || continue
        vendor=$(cat "$dev/vendor" 2>/dev/null)
        case $vendor in
            0x10de) gpu=nvidia ;;
            0x1002) [ "$gpu" = nvidia ] || gpu=amd ;;
            0x8086) [ "$gpu" = none ] && gpu=intel ;;
        esac
    done
    [ -n "$virt" ] && gpu=none
    [ -d /sys/firmware/efi ] && uefi=true
    printf '%s\n' "DETECT_LAPTOP=$laptop" "DETECT_VIRT=$virt" "DETECT_CPU=$cpu" \
        "DETECT_GPU=$gpu" "DETECT_UEFI=$uefi"
}

# Lit la sortie de detect_raw sans l'exécuter (elle peut venir d'une autre machine)
read_detect() {
    local k v
    while IFS='=' read -r k v; do
        case $k in
            DETECT_LAPTOP | DETECT_VIRT | DETECT_CPU | DETECT_GPU | DETECT_UEFI)
                printf -v "$k" '%s' "$v"
                ;;
        esac
    done
}

detect_hardware() {
    read_detect < <(detect_raw)
    info "Portable : $DETECT_LAPTOP · VM : ${DETECT_VIRT:-non} · CPU : $DETECT_CPU · GPU : $DETECT_GPU"
}

# ==================== Choix de la machine ====================

list_hosts() {
    local d
    for d in hosts/*/; do
        [ -f "$d/settings.nix" ] && basename "$d"
    done
}

select_host() {
    step "Machine"
    local choice
    choice=$( (list_hosts; echo "+ Nouvelle machine") |
        gum choose --header "Quelle machine configurer ?") || exit 1

    if [ "$choice" = "+ Nouvelle machine" ]; then
        IS_NEW=true
        while true; do
            ask HOST "Nom de la machine (dossier hosts/, ex: laptop-salon)" "" '^[a-z0-9][a-z0-9-]*$'
            [ -e "hosts/$HOST" ] && warn "hosts/$HOST existe déjà." || break
        done
    else
        IS_NEW=false
        HOST=$choice
    fi
}

# Charge les valeurs actuelles (machine existante) ou des valeurs proposées
load_defaults() {
    if [ "$IS_NEW" = false ]; then
        local json
        json=$("${NIX[@]}" eval --json --file "hosts/$HOST/settings.nix") ||
            die "hosts/$HOST/settings.nix illisible"
        get() { jq -r ".$1 // empty" <<<"$json"; }
        getl() { jq -r "(.$1 // []) | join(\" \")" <<<"$json"; }
        S_HOSTNAME=$(get hostName)
        S_USER=$(get username)
        S_GITNAME=$(get gitUsername)
        S_GITMAIL=$(get gitEmail)
        S_LOCALE=$(get locale)
        S_TZ=$(get timezone)
        S_KB=$(get keyboardLayout)
        S_KBOPT=$(get keyboardOptions)
        S_ROLES=$(getl roles)
        S_CPU=$(get cpu)
        S_GPU=$(get gpu)
        S_PASSMODE=$(get passwordMode)
        S_MODULES=$(getl features)
        S_HOMEMODULES=$(getl homeModules)
        S_DISK=$(get disk)
        S_ENCRYPT=$(jq -r '.encryptDisk // false' <<<"$json")
    else
        S_HOSTNAME="${HOST}-vabyz"
        S_USER=$USER
        S_DISK=""
        S_ENCRYPT=false
        S_GITNAME=$(git config --global user.name 2>/dev/null || echo "$USER")
        S_GITMAIL=$(git config --global user.email 2>/dev/null || true)
        S_LOCALE=${LANG:-fr_FR.UTF-8}
        [[ "$S_LOCALE" == C* || "$S_LOCALE" == POSIX ]] && S_LOCALE="fr_FR.UTF-8"
        S_TZ=$(timedatectl show -p Timezone --value 2>/dev/null || echo "America/Toronto")
        S_KB="fr,us"
        S_KBOPT="grp:alt_shift_toggle"
        S_CPU=$DETECT_CPU
        S_GPU=$DETECT_GPU
        S_PASSMODE=""
        S_HOMEMODULES=""

        local preset default_preset="workstation"
        [ "$DETECT_LAPTOP" = true ] && default_preset="laptop"
        [ -n "$DETECT_VIRT" ] && default_preset="vm"
        preset=$(gum choose --header "Préréglage de départ (modifiable ensuite)" \
            --selected "$default_preset" workstation laptop server vm minimal) || exit 1
        local var="PRESET_$preset" rvar="ROLES_$preset"
        S_MODULES=${!var}
        S_ROLES=${!rvar}
    fi
}

# ==================== Questions ====================

ask_identity() {
    step "Identité et langue"
    ask S_HOSTNAME "Nom réseau (hostname)" "$S_HOSTNAME" '^[a-zA-Z0-9-]+$'
    ask S_USER "Utilisateur" "$S_USER" '^[a-z_][a-z0-9_-]*$'
    ask S_GITNAME "Nom Git" "$S_GITNAME"
    ask S_GITMAIL "Email Git" "$S_GITMAIL"
    ask S_LOCALE "Langue (ex: fr_FR.UTF-8)" "$S_LOCALE" '^[A-Za-z_]+\.UTF-8$'
    ask S_TZ "Fuseau horaire (ex: Europe/Paris)" "$S_TZ" '^[A-Za-z_]+(/[A-Za-z_+-]+)*$'
    ask S_KB "Disposition clavier (ex: fr,us)" "$S_KB" '^[a-z]+(,[a-z]+)*$'
    ask S_KBOPT "Options clavier XKB" "$S_KBOPT"

    if [ "$REMOTE" = false ] && [ "$S_USER" != "$USER" ]; then
        warn "Les utilisateurs sont gérés par la config (mutableUsers = false) :"
        warn "« $USER » sera supprimé au profit de « $S_USER »."
        gum confirm "Continuer avec « $S_USER » ?" --default=false || exit 0
    fi

    step "Rôles et matériel"
    local r args=()
    for r in $S_ROLES; do args+=("--selected=$r"); done
    # shellcheck disable=SC2086  # découpage voulu de la liste
    S_ROLES=$(printf '%s\n' $ALL_ROLES |
        gum choose --no-limit --ordered --header "Rôles (laptop demande desktop, homelab demande server)" "${args[@]}" |
        tr '\n' ' ') || exit 1
    S_ROLES=${S_ROLES% }
    in_list laptop "$S_ROLES" && ! in_list desktop "$S_ROLES" && S_ROLES="desktop $S_ROLES"
    in_list homelab "$S_ROLES" && ! in_list server "$S_ROLES" && S_ROLES="server $S_ROLES"
    S_CPU=$(gum choose --header "Processeur" --selected "${S_CPU:-other}" amd intel other) || exit 1
    S_GPU=$(gum choose --header "Carte graphique" --selected "${S_GPU:-none}" nvidia amd intel none) || exit 1
}

# choose_modules <dossier> <sélection actuelle> → modules choisis (séparés par des espaces)
choose_modules() {
    local dir=$1 current=$2 header=$3 f name desc label
    local -a labels=() selected=()
    for f in "$dir"/*; do
        name=$(basename "$f" .nix)
        [ "$name" = default ] && continue
        [ -d "$f" ] && f="$f/default.nix"
        [ -f "$f" ] || continue
        desc=$(sed -n 's/^# desc: //p' "$f" | head -1 | tr ',' ';')
        label=$(printf '%-18s %s' "$name" "$desc")
        labels+=("$label")
        in_list "$name" "$current" && selected+=("--selected=$label")
    done
    local picked m out=""
    picked=$(printf '%s\n' "${labels[@]}" |
        gum choose --no-limit --ordered --header "$header" "${selected[@]}" |
        awk '{print $1}' | tr '\n' ' ') || return 1
    # Conserve l'ordre existant, les nouveaux modules sont ajoutés à la fin
    for m in $current; do in_list "$m" "$picked" && out+=" $m"; done
    for m in $picked; do in_list "$m" "$out" || out+=" $m"; done
    echo "${out# }"
}

ask_modules() {
    step "Modules système"
    S_MODULES=$(choose_modules modules/features "$S_MODULES" \
        "Fonctionnalités en plus des rôles (espace = cocher, entrée = valider)") || exit 1
    info "Système : ${S_MODULES:-aucun}"

    # Pré-sélection des modules home selon les modules système
    if [ "$IS_NEW" = true ]; then
        local m
        # Le rôle desktop apporte niri, noctalia et les dossiers XDG
        in_list desktop "$S_ROLES" && S_HOMEMODULES+=" niri noctalia xdg-dirs"
        in_list qemu "$S_MODULES" && S_HOMEMODULES+=" virtmanager"
    fi
    step "Modules home-manager"
    S_HOMEMODULES=$(choose_modules home/optional "$S_HOMEMODULES" \
        "Modules utilisateur (espace = cocher, entrée = valider)") || exit 1
    info "Home : ${S_HOMEMODULES:-aucun}"
}

# ==================== Mot de passe ====================

# Vérifie que la clé sops déchiffre bien le mot de passe de l'utilisateur
sops_check() {
    sudo env "SOPS_AGE_KEY_FILE=$SOPS_KEY" "$(command -v sops)" -d \
        --extract "[\"secret\"][\"users\"][\"$S_USER\"]" secrets/secrets.yaml >/dev/null 2>&1
}

install_sops_key() {
    local key
    if [ -f secrets/age-key.age ] &&
        gum confirm "Déchiffrer la clé depuis secrets/age-key.age (phrase de passe) ?"; then
        key=$(age -d secrets/age-key.age) || { warn "Phrase de passe incorrecte."; return 1; }
    else
        key=$(gum input --password --header "Colle ta clé privée age (AGE-SECRET-KEY-...)") || return 1
    fi
    key=$(grep -o 'AGE-SECRET-KEY-[A-Z0-9]*' <<<"$key" | head -1)
    [ -n "$key" ] || { warn "Clé invalide."; return 1; }
    printf '%s\n' "$key" | sudo install -D -m 0600 -o root -g root /dev/stdin "$SOPS_KEY"
    ok "Clé installée dans $SOPS_KEY"
}

setup_local_password() {
    if [ "$S_PASSMODE" = local ] && sudo test -s "$LOCAL_HASH" &&
        gum confirm "Garder le mot de passe local actuel ?"; then
        return 0
    fi
    local p1 p2
    while true; do
        p1=$(gum input --password --header "Mot de passe pour $S_USER") || exit 1
        p2=$(gum input --password --header "Confirmer le mot de passe") || exit 1
        [ -n "$p1" ] && [ "$p1" = "$p2" ] && break
        warn "Vide ou différent, recommence."
    done
    printf '%s' "$p1" | mkpasswd -m yescrypt -s |
        sudo install -D -m 0600 -o root -g root /dev/stdin "$LOCAL_HASH"
    ok "Hash écrit dans $LOCAL_HASH (hors dépôt)"
}

ask_password() {
    step "Mot de passe"
    local default="sops"
    [ -n "$S_PASSMODE" ] && default=$S_PASSMODE
    [ -z "$S_PASSMODE" ] && ! sudo test -f "$SOPS_KEY" && [ ! -f secrets/age-key.age ] && default="local"

    # --selected compare le libellé affiché (pas la valeur après le « | »)
    local l_sops="sops  — même mot de passe sur toutes tes machines (clé age requise)"
    local l_local="local — mot de passe propre à cette machine, stocké hors du dépôt"
    local l_default=$l_sops
    [ "$default" = local ] && l_default=$l_local
    S_PASSMODE=$(gum choose --header "Source du mot de passe" --selected "$l_default" \
        --label-delimiter "|" "$l_sops|sops" "$l_local|local") || exit 1

    if [ "$S_PASSMODE" = sops ]; then
        until sudo test -f "$SOPS_KEY" && sops_check; do
            if sudo test -f "$SOPS_KEY"; then
                warn "La clé de $SOPS_KEY ne déchiffre pas secret/users/$S_USER."
            else
                warn "Aucune clé age dans $SOPS_KEY."
            fi
            # Sans secret valide, mutableUsers = false bloquerait la connexion
            local next
            next=$(gum choose --header "Que faire ?" \
                "Installer une autre clé" "Passer en mot de passe local" "Annuler") || exit 1
            case $next in
                "Installer une autre clé") install_sops_key || true ;;
                "Passer en mot de passe local") S_PASSMODE=local; break ;;
                *) exit 0 ;;
            esac
        done
        [ "$S_PASSMODE" = sops ] && ok "Clé sops valide pour $S_USER"
    fi
    [ "$S_PASSMODE" = local ] && setup_local_password
    return 0
}

# ==================== Génération ====================

nix_list() {
    local m
    for m in $1; do printf '    "%s"\n' "$m"; done
}

# Lignes disk / encryptDisk de settings.nix (seulement si disko gère le disque)
disk_settings() {
    [ -n "$S_DISK" ] || return 0
    cat <<EOF
  # Disque effacé et partitionné par disko à l'installation (modules/core/disk.nix)
  disk = "$S_DISK";
  encryptDisk = $S_ENCRYPT;

EOF
}

write_settings() {
    mkdir -p "hosts/$HOST"
    cat >"hosts/$HOST/settings.nix" <<EOF
# Réglages de la machine « $HOST » — généré par install.sh, modifiable à la main.
# Valeurs par défaut et description des champs : lib/default.nix (defaultSettings).
{
  hostName = "$S_HOSTNAME";
  username = "$S_USER";
  gitUsername = "$S_GITNAME";
  gitEmail = "$S_GITMAIL";

  locale = "$S_LOCALE";
  timezone = "$S_TZ";
  keyboardLayout = "$S_KB";
  keyboardOptions = "$S_KBOPT";

  passwordMode = "$S_PASSMODE";

  # Rôles (modules/roles/) : desktop, laptop, server, homelab
  roles = [
$(nix_list "$S_ROLES")
  ];

$(disk_settings)
  # Matériel (modules/hardware/)
  cpu = "$S_CPU";
  gpu = "$S_GPU";

  # Fonctionnalités en plus de celles des rôles (modules/features/)
  features = [
$(nix_list "$S_MODULES")
  ];

  # Modules home-manager de home/optional/
  homeModules = [
$(nix_list "$S_HOMEMODULES")
  ];
}
EOF

    if [ "$REMOTE" = false ] && [ ! -f "hosts/$HOST/default.nix" ]; then
        cat >"hosts/$HOST/default.nix" <<EOF
# Réglages propres à « $HOST » (rôles et fonctionnalités sont choisis dans settings.nix)
{ ... }:
{
}
EOF
    fi
    ok "hosts/$HOST/settings.nix écrit"
}

write_hardware() {
    local file="hosts/$HOST/hardware.nix" args=()
    if [ "$IS_NEW" = false ] && [ -f "$file" ]; then
        gum confirm "Régénérer hosts/$HOST/hardware.nix depuis cette machine ?" --default=false ||
            return 0
    fi
    # Les partitions gérées par disko ne doivent pas être redéclarées
    grep -qs disko "hosts/$HOST/default.nix" && args+=(--no-filesystems)
    # shellcheck disable=SC2024  # le fichier est écrit dans le dépôt de l'utilisateur, pas par root
    sudo nixos-generate-config --show-hardware-config "${args[@]}" >"$file.tmp" ||
        die "nixos-generate-config a échoué"
    mv "$file.tmp" "$file"
    ok "$file généré"
}

show_summary() {
    step "Récapitulatif"
    local disk_line=""
    [ "$REMOTE" = true ] &&
        disk_line="Disque       : $S_DISK (EFFACÉ)$([ "$S_ENCRYPT" = true ] && echo " · chiffré")"
    gum style --border rounded --padding "0 2" --border-foreground 39 \
        "Machine      : $HOST $([ "$IS_NEW" = true ] && echo "(nouvelle)")" \
        ${disk_line:+"$disk_line"} \
        "Hostname     : $S_HOSTNAME" \
        "Utilisateur  : $S_USER" \
        "Git          : $S_GITNAME <$S_GITMAIL>" \
        "Langue/TZ    : $S_LOCALE · $S_TZ" \
        "Clavier      : $S_KB ($S_KBOPT)" \
        "Rôles        : $S_ROLES" \
        "Matériel     : CPU $S_CPU · GPU $S_GPU" \
        "Mot de passe : $S_PASSMODE" \
        "Fonctions    : ${S_MODULES:-(celles des rôles)}" \
        "Home         : $S_HOMEMODULES"
    gum confirm "Écrire cette configuration ?" || { info "Annulé, rien n'a été modifié."; exit 0; }
}

apply() {
    step "Application"
    # Le flake ne voit que les fichiers suivis par git
    git add "hosts/$HOST"

    info "Vérification de la configuration..."
    "${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.system.build.toplevel.drvPath" >/dev/null ||
        die "La configuration ne s'évalue pas : corrige hosts/$HOST puis relance."
    ok "Configuration valide"

    local action
    action=$(gum choose --header "Appliquer maintenant ?" --label-delimiter "|" \
        "switch — appliquer tout de suite|switch" \
        "boot   — appliquer au prochain démarrage|boot" \
        "test   — essayer sans créer de génération|test" \
        "rien   — juste écrire les fichiers|none") || exit 1
    if [ "$action" != none ]; then
        sudo env "NIX_CONFIG=$NIX_CONFIG" nixos-rebuild "$action" --flake ".#$HOST" ||
            die "nixos-rebuild a échoué, voir les logs ci-dessus."
        ok "nixos-rebuild $action terminé"
    fi

    if gum confirm "Créer un commit git pour hosts/$HOST ?"; then
        git -c user.name="$S_GITNAME" -c user.email="$S_GITMAIL" \
            commit -m "hosts/$HOST: configuration via install.sh" -- "hosts/$HOST" &&
            info "Pense à faire git push pour le partager avec tes autres machines."
    fi
}

# ==================== Installation à distance ====================

TMP_DIR=""
cleanup() { [ -z "$TMP_DIR" ] || rm -rf "$TMP_DIR"; }
trap cleanup EXIT

choose_mode() {
    REMOTE=false
    local mode
    mode=$(gum choose --header "Que veux-tu faire ?" --label-delimiter "|" \
        "Configurer cette machine (NixOS déjà installé)|local" \
        "Installer une nouvelle machine à distance (clé USB NixOS, disque effacé)|remote") || exit 1
    [ "$mode" = remote ] && REMOTE=true
    return 0
}

# Connexion à la machine démarrée sur la clé USB NixOS (utilisateur nixos)
remote_connect() {
    step "Machine à installer"
    [ -f "$HOME/.ssh/id_ed25519.pub" ] || [ -f "$HOME/.ssh/id_rsa.pub" ] ||
        die "Aucune clé SSH dans ~/.ssh : crée-en une avec ssh-keygen -t ed25519."
    ask TARGET "Adresse de la machine (IP ou nom, ex: 192.168.1.50)" "" '^[A-Za-z0-9.:-]+$'
    SSH=(ssh -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$TMP_DIR/known_hosts"
        -o ConnectTimeout=10 "nixos@$TARGET")

    if ! "${SSH[@]}" -o BatchMode=yes true 2>/dev/null; then
        info "Sur la machine, donne un mot de passe temporaire à l'utilisateur nixos : passwd"
        gum confirm "C'est fait ?" || exit 0
        ssh-copy-id -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$TMP_DIR/known_hosts" \
            "nixos@$TARGET" || die "Connexion SSH impossible à nixos@$TARGET."
    fi
    "${SSH[@]}" -o BatchMode=yes 'mountpoint -q /iso' 2>/dev/null ||
        die "$TARGET n'est pas démarrée sur la clé USB NixOS (pas de /iso) : rien ne sera effacé."
    ok "Connecté à nixos@$TARGET (clé USB NixOS)"
}

remote_detect() {
    read_detect < <("${SSH[@]}" bash -s <<<"$(declare -f detect_raw); detect_raw")
    [ "$DETECT_UEFI" = true ] ||
        die "La machine a démarré en mode BIOS : vabyzOS s'installe en UEFI (réglage du firmware)."
    info "Portable : $DETECT_LAPTOP · VM : ${DETECT_VIRT:-non} · CPU : $DETECT_CPU · GPU : $DETECT_GPU"
}

# Liste les disques de la machine distante : « libellé|chemin stable » (sans la clé USB)
# shellcheck disable=SC2016  # script exécuté sur la machine distante
REMOTE_DISKS='
usb=$(lsblk -no PKNAME "$(findmnt -no SOURCE /iso)" 2>/dev/null)
for d in /sys/block/*; do
    n=${d##*/}
    case $n in loop* | ram* | zram* | sr* | dm-* | md* | *boot* | *rpmb) continue ;; esac
    [ "$n" = "$usb" ] && continue
    size=$(cat "$d/size")
    [ "$size" -gt 0 ] || continue
    id="" fallback=""
    for l in /dev/disk/by-id/*; do
        [ "$(readlink -f "$l")" = "/dev/$n" ] || continue
        case ${l##*/} in
            *-part*) ;;
            wwn-* | nvme-eui.* | nvme-nvme.*) fallback=$l ;;
            *) id=$l ;;
        esac
    done
    id=${id:-${fallback:-/dev/$n}}
    model=$(cat "$d/device/model" 2>/dev/null | tr -s " " | sed "s/ *$//")
    echo "$n · $((size * 512 / 1000000000)) Go · ${model:-?}|$id"
done'

remote_disk() {
    step "Disque"
    local disks
    disks=$("${SSH[@]}" bash -s <<<"$REMOTE_DISKS") || die "Lecture des disques impossible."
    [ -n "$disks" ] || die "Aucun disque trouvé sur la machine (hors clé USB)."
    S_DISK=$(gum choose --header "Disque à EFFACER pour installer vabyzOS" --label-delimiter "|" \
        <<<"$disks") || exit 1
    case $S_DISK in
        /dev/disk/by-id/*) ;;
        *) warn "Pas d'identifiant stable pour ce disque : $S_DISK peut changer d'un démarrage à l'autre." ;;
    esac

    local default=false
    [ "$DETECT_LAPTOP" = true ] && default=true
    S_ENCRYPT=false
    if gum confirm "Chiffrer le disque (LUKS) ? La phrase de passe sera demandée à chaque démarrage." \
        --default=$default; then
        S_ENCRYPT=true
    fi
    ok "Disque : $S_DISK$([ "$S_ENCRYPT" = true ] && echo " (chiffré)")"
}

remote_facter() {
    step "Matériel détaillé (nixos-facter)"
    mkdir -p "hosts/$HOST"
    # shellcheck disable=SC2016  # développé sur la machine distante
    "${SSH[@]}" 'if command -v nixos-facter >/dev/null; then sudo nixos-facter
        else sudo nix --extra-experimental-features "nix-command flakes" run nixpkgs#nixos-facter; fi' \
        >"$TMP_DIR/facter.json" || die "nixos-facter a échoué."
    jq -e '.version' "$TMP_DIR/facter.json" >/dev/null || die "Rapport nixos-facter illisible."
    mv "$TMP_DIR/facter.json" "hosts/$HOST/facter.json"
    # facter.json remplace l'ancien hardware.nix (qui pouvait déclarer d'autres partitions)
    [ -f "hosts/$HOST/hardware.nix" ] && git rm -q -f "hosts/$HOST/hardware.nix"
    ok "hosts/$HOST/facter.json écrit"
}

# Phrase de passe LUKS : fichier temporaire transmis à disko, jamais copié sur la machine
remote_disk_key() {
    [ "$S_ENCRYPT" = true ] || return 0
    local p1 p2
    while true; do
        p1=$(gum input --password --header "Phrase de passe du disque (au démarrage)") || exit 1
        p2=$(gum input --password --header "Confirmer la phrase de passe") || exit 1
        [ ${#p1} -ge 8 ] && [ "$p1" = "$p2" ] && break
        warn "Trop courte (8 caractères minimum) ou différente, recommence."
    done
    printf '%s' "$p1" >"$TMP_DIR/disk.key"
}

# Mot de passe : sops (clé age propre à la machine) ou local (hash déposé sur la machine)
remote_password() {
    step "Mot de passe"
    local l_sops="sops  — même mot de passe que tes autres machines (nouvelle clé age pour celle-ci)"
    local l_local="local — mot de passe propre à cette machine, stocké hors du dépôt"
    S_PASSMODE=$(gum choose --header "Source du mot de passe" --label-delimiter "|" \
        "$l_sops|sops" "$l_local|local") || exit 1

    if [ "$S_PASSMODE" = sops ]; then
        sops -d --extract "[\"secret\"][\"users\"][\"$S_USER\"]" secrets/secrets.yaml >/dev/null 2>&1 ||
            die "Ta clé age (~/.config/sops/age/keys.txt) ne déchiffre pas secrets/secrets.yaml : impossible d'ajouter la machine."
        mkdir -p "$TMP_DIR/files/var/lib/sops-nix"
        age-keygen -o "$TMP_DIR/files/var/lib/sops-nix/key.txt" 2>/dev/null
        chmod 600 "$TMP_DIR/files/var/lib/sops-nix/key.txt"
        AGE_PUB=$(age-keygen -y "$TMP_DIR/files/var/lib/sops-nix/key.txt")
        ok "Clé age de la machine : $AGE_PUB"
    else
        local p1 p2
        while true; do
            p1=$(gum input --password --header "Mot de passe pour $S_USER") || exit 1
            p2=$(gum input --password --header "Confirmer le mot de passe") || exit 1
            [ -n "$p1" ] && [ "$p1" = "$p2" ] && break
            warn "Vide ou différent, recommence."
        done
        mkdir -p "$TMP_DIR/files/var/lib/vabyzos"
        printf '%s' "$p1" | mkpasswd -m yescrypt -s >"$TMP_DIR/files${LOCAL_HASH}"
        chmod 600 "$TMP_DIR/files${LOCAL_HASH}"
    fi
}

# Ajoute (ou remplace) la clé age de la machine dans .sops.yaml, puis rechiffre les secrets
add_sops_recipient() {
    [ "$S_PASSMODE" = sops ] || return 0
    if grep -q "&$HOST age1" .sops.yaml; then
        sed -i "s|&$HOST age1[a-z0-9]*|\&$HOST $AGE_PUB|" .sops.yaml
    else
        sed -i "/^keys:/a\\  - \&$HOST $AGE_PUB" .sops.yaml
        # après le dernier destinataire « - *nom » de creation_rules
        awk -v line="          - *$HOST" '
            NR == FNR { if ($0 ~ /^ *- \*/) last = FNR; next }
            { print } FNR == last { print line }' .sops.yaml .sops.yaml >"$TMP_DIR/sops.yaml"
        cat "$TMP_DIR/sops.yaml" >.sops.yaml
    fi
    sops updatekeys -y secrets/secrets.yaml >/dev/null 2>&1 || die "sops updatekeys a échoué."
    ok ".sops.yaml mis à jour, secrets rechiffrés pour $HOST"
}

eval_host() { "${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.$1" 2>/dev/null; }

# fleet.nix : ajoute la machine à la liste du parc
fleet_add_machine() {
    grep -qE "^  machines = \[.*\"$HOST\"" fleet.nix && return 0
    sed -i "s|^\(  machines = \[.*\) \];|\1 \"$HOST\" ];|" fleet.nix
    grep -qE "^  machines = \[.*\"$HOST\"" fleet.nix || warn "Ajoute \"$HOST\" à machines dans fleet.nix."
}

# Syncthing : certificat généré ici, identifiant écrit dans fleet.nix avant l'installation
remote_syncthing() {
    [ "$(eval_host vabyz.features.syncthing.enable)" = true ] || return 0
    local home="$TMP_DIR/syncthing" id
    "${NIX[@]}" run nixpkgs#syncthing -- generate --home="$home" >/dev/null 2>&1 ||
        die "Génération du certificat Syncthing impossible."
    id=$("${NIX[@]}" run nixpkgs#syncthing -- device-id --home="$home")
    mkdir -p "$TMP_DIR/files/var/lib/vabyzos/syncthing"
    cp "$home/cert.pem" "$home/key.pem" "$TMP_DIR/files/var/lib/vabyzos/syncthing/"
    chmod 600 "$TMP_DIR/files/var/lib/vabyzos/syncthing/"*.pem
    if grep -qE "^      $HOST = \"" fleet.nix; then
        sed -i "s|^      $HOST = \"[^\"]*\";|      $HOST = \"$id\";|" fleet.nix
    else
        sed -i "/^    devices = {$/a\\      $HOST = \"$id\";" fleet.nix
    fi
    ok "Syncthing : $id ajouté à fleet.nix"
}

# VPN : clé d'accès à usage unique créée sur le serveur Headscale, déposée sur la machine
remote_vpn() {
    [ "$(eval_host vabyz.features.vpn.enable)" = true ] || return 0
    local hl base server pw users uid count key
    hl=$(eval_host vabyz.network.homelab.host)
    if [ "$hl" = "$HOST" ]; then
        info "Cette machine est le serveur Headscale : elle rejoindra son propre VPN à la main (voir README)."
        return 0
    fi
    base=$(eval_host vabyz.network.baseDomain)
    server="$hl.$base"
    ssh -o BatchMode=yes -o ConnectTimeout=5 "$USER@$server" true 2>/dev/null ||
        server=$(eval_host vabyz.network.homelab.address)
    step "VPN (Headscale sur $server)"
    pw=$(gum input --password --header "Mot de passe sudo de $USER sur $server") || exit 1
    users=$(printf '%s\n' "$pw" | ssh -o ConnectTimeout=10 "$USER@$server" \
        'sudo -S -p "" headscale users list -o json') || die "Lecture des utilisateurs Headscale impossible."
    count=$(jq 'length' <<<"$users")
    if [ "$count" -eq 1 ]; then
        uid=$(jq -r '.[0].id' <<<"$users")
    else
        uid=$(jq -r '.[] | "\(.name)|\(.id)"' <<<"$users" |
            gum choose --header "Utilisateur Headscale" --label-delimiter "|") || exit 1
    fi
    key=$(printf '%s\n' "$pw" | ssh -o ConnectTimeout=10 "$USER@$server" \
        "sudo -S -p '' headscale preauthkeys create --user $uid --expiration 1h -o json" |
        jq -r '.key') || die "Création de la clé VPN impossible."
    [ -n "$key" ] && [ "$key" != null ] || die "Clé VPN vide."
    mkdir -p "$TMP_DIR/files/var/lib/vabyzos"
    printf '%s' "$key" >"$TMP_DIR/files/var/lib/vabyzos/vpn-authkey"
    chmod 600 "$TMP_DIR/files/var/lib/vabyzos/vpn-authkey"
    ok "Clé VPN prête (usage unique, valable 1 h)"
}

# Commit + push : Comin déploie ce qui est sur GitHub, la machine doit y être avant d'exister
remote_commit() {
    step "Publication"
    local files=("hosts/$HOST" fleet.nix .sops.yaml secrets/secrets.yaml)
    git add -- "${files[@]}"
    git status --short -- "${files[@]}"
    gum confirm "Créer le commit et le pousser (git push) ? Nécessaire avant l'installation." ||
        die "Annulé avant l'installation : les fichiers sont modifiés mais rien n'est effacé."
    git -c user.name="$S_GITNAME" -c user.email="$S_GITMAIL" \
        commit -q -m "hosts/$HOST: nouvelle machine via install.sh" -- "${files[@]}"
    git push || die "git push a échoué : pousse le commit, puis relance l'installation."
    ok "Commit poussé"
}

remote_install() {
    step "Installation"
    local confirm
    confirm=$(gum input --header "Tape EFFACER pour effacer $S_DISK sur $TARGET et installer $HOST") || exit 1
    [ "$confirm" = EFFACER ] || die "Annulé : rien n'a été effacé."

    local args=(--flake ".#$HOST" --target-host "nixos@$TARGET"
        --ssh-option "UserKnownHostsFile=$TMP_DIR/known_hosts")
    if [ -d "$TMP_DIR/files" ]; then
        args+=(--extra-files "$TMP_DIR/files")
        [ -d "$TMP_DIR/files/var/lib/sops-nix" ] && args+=(--chown /var/lib/sops-nix 0:0)
        [ -d "$TMP_DIR/files/var/lib/vabyzos" ] && args+=(--chown /var/lib/vabyzos 0:0)
    fi
    [ "$S_ENCRYPT" = true ] && args+=(--disk-encryption-keys /tmp/vabyz-disk.key "$TMP_DIR/disk.key")
    "${NIX[@]}" run nixpkgs#nixos-anywhere -- "${args[@]}" ||
        die "nixos-anywhere a échoué, voir les logs ci-dessus."
    ok "$HOST est installée et redémarre"
    [ -f "$TMP_DIR/files/var/lib/vabyzos/vpn-authkey" ] &&
        info "Elle rejoindra le VPN toute seule : ssh $S_USER@$HOST.$(eval_host vabyz.network.baseDomain)"
    return 0
}

remote_main() {
    TMP_DIR=$(mktemp -d)
    chmod 700 "$TMP_DIR"
    remote_connect
    remote_detect
    select_host
    load_defaults
    S_CPU=$DETECT_CPU
    S_GPU=$DETECT_GPU
    remote_disk
    ask_identity
    ask_modules
    remote_password
    show_summary
    remote_disk_key
    remote_facter
    write_settings
    git add "hosts/$HOST"
    fleet_add_machine
    "${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.system.build.toplevel.drvPath" >/dev/null ||
        die "La configuration ne s'évalue pas : corrige hosts/$HOST puis relance."
    ok "Configuration valide"
    add_sops_recipient
    remote_syncthing
    remote_vpn
    remote_commit
    remote_install
}

# ==================== Main ====================

main() {
    [ -f /etc/NIXOS ] || grep -qi nixos /etc/os-release 2>/dev/null ||
        die "Ce script fonctionne uniquement sur NixOS."
    [ "$(id -u)" -ne 0 ] || die "Lance le script avec ton utilisateur (sudo sera demandé au besoin)."

    load_tools
    clear
    gum style --border double --padding "0 2" --border-foreground 39 --bold \
        "🚀 vabyzOS — installateur" "Configurer cette machine ou en installer une nouvelle"

    locate_repo
    choose_mode
    if [ "$REMOTE" = true ]; then
        remote_main
        ok "Terminé !"
        return 0
    fi
    detect_hardware
    select_host
    load_defaults
    ask_identity
    ask_modules
    ask_password
    show_summary
    write_settings
    write_hardware
    apply
    ok "Terminé !"
}

main "$@"
