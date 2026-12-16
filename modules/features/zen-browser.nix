# desc: Navigateur Zen
{
  config,
  lib,
  inputs,
  pkgs,
  ...
}:
{
  options.vabyz.features."zen-browser".enable = lib.mkEnableOption "Navigateur Zen";

  config = lib.mkIf config.vabyz.features."zen-browser".enable {
    environment.systemPackages = [
      inputs.zen-browser.packages.${pkgs.stdenv.hostPlatform.system}.default
    ];
  };
}
