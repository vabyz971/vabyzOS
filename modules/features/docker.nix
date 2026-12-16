# desc: Docker + docker-compose
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.docker.enable = lib.mkEnableOption "Docker + docker-compose";

  config = lib.mkIf config.vabyz.features.docker.enable {
    virtualisation.docker = {
      enable = true;
      package = pkgs.docker_29;
    };

    virtualisation.docker.enableOnBoot = false;

    environment.systemPackages = with pkgs; [
      docker-compose
    ];
  };
}
