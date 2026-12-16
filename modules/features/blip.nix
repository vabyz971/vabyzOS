# desc: Blip (+ portails XDG)
{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:
{
  options.vabyz.features.blip.enable = lib.mkEnableOption "Blip (+ portails XDG)";

  config = lib.mkIf config.vabyz.features.blip.enable {
    # Blip a besoin des portails XDG
    vabyz.features.portals.enable = true;
    programs.blip = {
      enable = true;
      package = inputs.blip.packages.${pkgs.stdenv.hostPlatform.system}.default;
    };
  };
}
