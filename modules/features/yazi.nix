# desc: Gestionnaire de fichiers terminal Yazi
{ config, lib, ... }:
{
  options.vabyz.features.yazi.enable = lib.mkEnableOption "Gestionnaire de fichiers terminal Yazi";

  config = lib.mkIf config.vabyz.features.yazi.enable {
    # Gestionnaire de fichiers terminal (remplace nautilus sur petits disques).
    # Ouvre les fichiers via $EDITOR / xdg-open depuis ghostty.
    programs.yazi.enable = true;
  };
}
