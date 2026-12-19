# desc: Synchronisation de dossiers entre les machines du parc (Syncthing, par le VPN)
# Les machines et les dossiers partagés sont déclarés dans fleet.nix (section sync).
# Syncthing ne passe que par le VPN : pas de découverte globale, pas de relais,
# chaque machine est jointe par son nom MagicDNS (<machine>.<baseDomain>).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz;
  user = cfg.user.name;
  home = config.users.users.${user}.home;
  me = cfg.host.name;

  # Machines connues (identifiant rempli), sauf celle-ci
  peers = lib.filterAttrs (name: id: name != me && id != "") cfg.sync.devices;

  # Machines concernées par un dossier (null = toutes)
  folderHosts = f: if f.devices == null then lib.attrNames cfg.sync.devices else f.devices;
  myFolders = lib.filterAttrs (_: f: lib.elem me (folderHosts f)) cfg.sync.folders;

  # Certificat préparé par install.sh (installation à distance) : son identifiant est déjà
  # dans fleet.nix, la machine est donc reconnue par le parc dès son premier démarrage.
  seed = "/var/lib/vabyzos/syncthing";
  configDir = "${home}/.config/syncthing";
  installSeed = pkgs.writeShellScript "syncthing-seed" ''
    if [ -f ${seed}/cert.pem ] && [ -f ${seed}/key.pem ] && [ ! -f ${configDir}/cert.pem ]; then
      ${pkgs.coreutils}/bin/install -d -m 0700 -o ${user} -g ${
        config.users.users.${user}.group
      } ${configDir}
      ${pkgs.coreutils}/bin/install -m 0600 -o ${user} -g ${config.users.users.${user}.group} \
        ${seed}/cert.pem ${seed}/key.pem ${configDir}/
    fi
    ${pkgs.coreutils}/bin/rm -rf ${seed}
  '';
in
{
  options.vabyz = {
    features.syncthing.enable = lib.mkEnableOption "Synchronisation de dossiers (Syncthing par le VPN)";

    sync = {
      devices = mkOption {
        type = types.attrsOf types.str;
        default = { };
        example = {
          workstation = "AAAAAAA-BBBBBBB-CCCCCCC-DDDDDDD-EEEEEEE-FFFFFFF-GGGGGGG-HHHHHHH";
        };
        description = ''
          Identifiant Syncthing de chaque machine (nom dans hosts/ → identifiant).
          Une machine dont l'identifiant est vide est ignorée.
        '';
      };

      folders = mkOption {
        type = types.attrsOf (
          types.submodule {
            options = {
              path = mkOption {
                type = types.str;
                description = "Chemin du dossier, relatif au dossier personnel.";
              };
              devices = mkOption {
                type = types.nullOr (types.listOf types.str);
                default = null;
                description = "Machines qui partagent ce dossier (null = toutes celles de sync.devices).";
              };
            };
          }
        );
        default = { };
        description = "Dossiers synchronisés (identifiant du dossier → réglages).";
      };
    };
  };

  config = lib.mkIf cfg.features.syncthing.enable {
    assertions = [
      {
        assertion = cfg.features.vpn.enable;
        message = "vabyz.features.syncthing a besoin du VPN du parc (vabyz.features.vpn.enable).";
      }
    ];

    services.syncthing = {
      enable = true;
      inherit user;
      group = config.users.users.${user}.group;
      dataDir = home;
      inherit configDir;
      # fleet.nix fait foi : les ajouts faits dans l'interface web sont écrasés
      overrideDevices = true;
      overrideFolders = true;

      settings = {
        options = {
          globalAnnounceEnabled = false;
          localAnnounceEnabled = false;
          relaysEnabled = false;
          natEnabled = false;
          urAccepted = -1;
        };

        devices = lib.mapAttrs (name: id: {
          inherit id;
          addresses = [
            "tcp://${name}.${cfg.network.baseDomain}:22000"
            "quic://${name}.${cfg.network.baseDomain}:22000"
          ];
        }) peers;

        folders = lib.mapAttrs (id: f: {
          inherit id;
          path = "${home}/${f.path}";
          devices = lib.filter (n: peers ? ${n}) (folderHosts f);
          # Fichiers supprimés ou remplacés gardés 30 jours dans .stversions
          versioning = {
            type = "trashcan";
            params.cleanoutDays = "30";
          };
        }) myFolders;
      };
    };
    # Port 22000 : non ouvert, joignable seulement par tailscale0 (interface de confiance)

    # Avant le premier démarrage : met en place le certificat préparé par install.sh
    # (« + » : exécuté en root, le dossier personnel appartient à l'utilisateur)
    systemd.services.syncthing.serviceConfig.ExecStartPre = lib.mkBefore [ "+${installSeed}" ];
  };
}
