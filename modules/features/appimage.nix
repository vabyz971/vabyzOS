# desc: Support des AppImage
{ config, lib, ... }:
{
  options.vabyz.features.appimage.enable = lib.mkEnableOption "Support des AppImage";

  config = lib.mkIf config.vabyz.features.appimage.enable {
    # Appimage
    programs.appimage = {
      enable = true;
      binfmt = true;
    };
  };
}
