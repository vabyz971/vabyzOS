# desc: Serveur SSH (clés uniquement) pour administrer la machine à distance
# Clés autorisées : tous les fichiers *.pub de ssh-keys/ (une clé publique par poste client).
{ config, lib, ... }:
let
  user = config.vabyz.user.name;
  keyDir = ../../ssh-keys;
  keyFiles = builtins.filter (lib.hasSuffix ".pub") (builtins.attrNames (builtins.readDir keyDir));
in
{
  options.vabyz.features.ssh.enable = lib.mkEnableOption "Serveur SSH (clés uniquement)";

  config = lib.mkIf config.vabyz.features.ssh.enable {
    services.openssh = {
      enable = true;
      openFirewall = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        AllowUsers = [ user ];
      };
    };

    users.users.${user}.openssh.authorizedKeys.keys = map (
      f: lib.fileContents (keyDir + "/${f}")
    ) keyFiles;
  };
}
