# desc: Kernel Zen (unstable, performances desktop)
# Kernel Zen : performances desktop, mais gros modules.
# Optionnel et explicite par host (défaut NixOS : linuxPackages).
# Pris sur unstable : les modules qui en dépendent (driver NVIDIA, v4l2loopback)
# suivent alors aussi unstable et restent à jour.
{
  config,
  lib,
  pkgs-unstable,
  ...
}:
{
  options.vabyz.features."zen-kernel".enable =
    lib.mkEnableOption "Kernel Zen (unstable, performances desktop)";

  config = lib.mkIf config.vabyz.features."zen-kernel".enable {
    boot.kernelPackages = pkgs-unstable.linuxPackages_zen;
  };
}
