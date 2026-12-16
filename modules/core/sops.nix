{ config, lib, ... }:
let
  user = config.vabyz.user;
in
{
  sops = {
    defaultSopsFile = ../../secrets/secrets.yaml;
    defaultSopsFormat = "yaml";
    age.keyFile = "/var/lib/sops-nix/key.txt";

    # Mot de passe de l'utilisateur principal (uniquement en passwordMode = "sops")
    secrets = lib.mkIf (user.passwordMode == "sops") {
      "secret/users/${user.name}" = {
        neededForUsers = true;
      };
    };
  };
}
