# desc: Navigateur Vivaldi
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.vivaldi.enable = lib.mkEnableOption "Navigateur Vivaldi";

  config = lib.mkIf config.vabyz.features.vivaldi.enable {
    environment.systemPackages = with pkgs; [
      vivaldi
      vivaldi-ffmpeg-codecs
    ];
  };
}
