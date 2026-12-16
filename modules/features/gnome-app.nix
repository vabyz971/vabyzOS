# desc: Apps GNOME : secrets, disques, seahorse, warp
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features."gnome-app".enable =
    lib.mkEnableOption "Apps GNOME : secrets, disques, seahorse, warp";

  config = lib.mkIf config.vabyz.features."gnome-app".enable {
    environment.systemPackages = with pkgs; [
      gnome-secrets
      gnome-keyring
      gnome-nettool
      gnome-disk-utility
      seahorse
      poppler
    ];
  };
}
