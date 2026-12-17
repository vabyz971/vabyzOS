# desc: Déploiement automatique : la machine applique les commits poussés sur le dépôt (Comin)
# Remplace system.autoUpgrade. Le dépôt et la branche sont réglés dans fleet.nix (section deploy).
#   - branche main                 : appliquée (switch) dès qu'un nouveau commit est poussé
#   - branche testing-<machine>    : appliquée à l'essai (test), sans entrée au démarrage ;
#                                    un redémarrage revient à la dernière version de main
# Suivi : `comin status` sur la machine.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.vabyz;
in
{
  options.vabyz = {
    features.comin.enable = lib.mkEnableOption "Déploiement automatique depuis le dépôt Git (Comin)";

    deploy = {
      url = mkOption {
        type = types.str;
        default = "https://github.com/vabyz971/vabyzOS.git";
        description = "Dépôt Git que les machines suivent.";
      };
      branch = mkOption {
        type = types.str;
        default = "main";
        description = "Branche appliquée sur toutes les machines.";
      };
      pollSeconds = mkOption {
        type = types.int;
        default = 120;
        description = "Intervalle de vérification du dépôt, en secondes.";
      };
    };
  };

  config = lib.mkIf cfg.features.comin.enable {
    services.comin = {
      enable = true;
      package = inputs.comin.packages.${pkgs.stdenv.hostPlatform.system}.comin;
      # Nom de la configuration dans le flake (hosts/<nom>), pas networking.hostName
      hostname = cfg.host.name;
      remotes = [
        {
          name = "origin";
          inherit (cfg.deploy) url;
          branches.main.name = cfg.deploy.branch;
          poller.period = cfg.deploy.pollSeconds;
        }
      ];
      # Notification de bureau à chaque déploiement
      desktop.enable = lib.elem "desktop" cfg.roles;
    };
  };
}
