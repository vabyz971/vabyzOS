# desc: Écran de connexion Noctalia
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features."noctalia-greeter".enable = lib.mkEnableOption "Écran de connexion Noctalia";

  config = lib.mkIf config.vabyz.features."noctalia-greeter".enable {
    services.displayManager.noctalia-greeter = {
      enable = true;
      settings = {
        keyboard.layout = "fr";
        cursor = {
          theme = "Bibata-Modern-Ice";
          size = 24;
          path = "${pkgs.bibata-cursors}/share/icons";
        };
      };
    };

    # Synchronisation avec noctalia
    security.polkit = {
      enable = true;
      extraConfig = ''
        polkit.addRule(function(action, subject) {
          var allowedUsers = [ "${config.vabyz.user.name}" ];

          if (action.id == "org.noctalia.greeter.sync-appearance" &&
              action.lookup("program") == "${pkgs.noctalia-greeter}/bin/noctalia-greeter-apply-appearance" &&
              action.lookup("user") == "root" &&
              subject.local && subject.active &&
              allowedUsers.indexOf(subject.user) >= 0) {
            return polkit.Result.YES;
          }
        });
      '';
    };
  };
}
