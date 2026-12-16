# desc: Shell / barre Noctalia
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.noctalia.enable = lib.mkEnableOption "Shell / barre Noctalia";

  config = lib.mkIf config.vabyz.features.noctalia.enable {
    programs.noctalia = {
      enable = true;

      # Enables NetworkManager, Bluetooth, UPower, and a power profile service.
      recommendedServices.enable = true;
    };

    environment.systemPackages = [
      pkgs.brightnessctl
      pkgs.ddcutil
    ];

    # Required for ddcutil
    hardware.i2c.enable = true;
  };
}
