# Options communes de vabyzOS (espace vabyz.*).
# Sur une machine du parc, elles sont remplies depuis hosts/<nom>/settings.nix
# (voir lib/default.nix, settingsModule). Dans un autre flake, on les règle directement.
{ lib, config, ... }:
let
  inherit (lib) mkOption types;
in
{
  options.vabyz = {
    host.name = mkOption {
      type = types.str;
      description = "Nom de la machine dans le flake (nixosConfigurations.<nom>), utilisé pour les mises à jour.";
    };

    user = {
      name = mkOption {
        type = types.str;
        default = "vabyz971";
        description = "Utilisateur principal.";
      };
      description = mkOption {
        type = types.str;
        default = config.vabyz.user.name;
        defaultText = lib.literalExpression "config.vabyz.user.name";
        description = "Nom affiché de l'utilisateur principal.";
      };
      gitName = mkOption {
        type = types.str;
        default = config.vabyz.user.name;
        defaultText = lib.literalExpression "config.vabyz.user.name";
        description = "Nom utilisé par git.";
      };
      gitEmail = mkOption {
        type = types.str;
        default = "";
        description = "Adresse utilisée par git.";
      };
      passwordMode = mkOption {
        type = types.enum [
          "sops"
          "local"
        ];
        default = "sops";
        description = ''
          sops  : hash du mot de passe dans secrets/secrets.yaml (même mot de passe partout).
          local : hash dans /var/lib/vabyzos/password.hash, écrit par install.sh (hors git).
        '';
      };
      homeModules = mkOption {
        type = types.listOf types.str;
        default = [ ];
        description = "Modules home-manager de home/optional/ à activer pour l'utilisateur principal.";
      };
    };

    locale = mkOption {
      type = types.str;
      default = "fr_FR.UTF-8";
    };
    timezone = mkOption {
      type = types.str;
      default = "America/Toronto";
    };
    keyboard = {
      layout = mkOption {
        type = types.str;
        default = "fr,us";
      };
      options = mkOption {
        type = types.str;
        default = "grp:alt_shift_toggle";
      };
    };

    roles = mkOption {
      type = types.listOf (
        types.enum [
          "desktop"
          "laptop"
          "server"
          "homelab"
        ]
      );
      default = [ ];
      example = [
        "desktop"
        "laptop"
      ];
      description = ''
        Rôles de la machine (modules/roles/). Chaque rôle active un ensemble de
        fonctionnalités par défaut. laptop suppose desktop, homelab suppose server.
      '';
    };
  };

  config.assertions = [
    {
      assertion = lib.elem "laptop" config.vabyz.roles -> lib.elem "desktop" config.vabyz.roles;
      message = "vabyz.roles : le rôle laptop demande aussi le rôle desktop.";
    }
    {
      assertion = lib.elem "homelab" config.vabyz.roles -> lib.elem "server" config.vabyz.roles;
      message = "vabyz.roles : le rôle homelab demande aussi le rôle server.";
    }
  ];
}
