# desc: Compositeur Wayland Niri
{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:
{
  options.vabyz.features.niri.enable = lib.mkEnableOption "Compositeur Wayland Niri";

  config = lib.mkIf config.vabyz.features.niri.enable {
    # DOC : https://github.com/sodiboo/niri-flake/blob/main/docs.md#programsnirisettings

    nixpkgs.overlays = [ inputs.niri.overlays.niri ];
    programs.niri = {
      enable = true;
      useNautilus = true;
      # Skip les test uniter pour la detection de GPU car il n'est pas présent en sandbox
      package = pkgs.niri-unstable;
    };

    environment.systemPackages = with pkgs; [
      gpu-screen-recorder
      xwayland-satellite
    ];
  };
}
