# desc: OpenRGB (éclairage RGB)
{ config, lib, ... }:
{
  options.vabyz.features.openrgb.enable = lib.mkEnableOption "OpenRGB (éclairage RGB)";

  config = lib.mkIf config.vabyz.features.openrgb.enable {
    services.udev.enable = true;
    services.hardware.openrgb.enable = true;
  };
}
