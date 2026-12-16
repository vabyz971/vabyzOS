# desc: VPN Tailscale
{ config, lib, ... }:
{
  options.vabyz.features.vpn.enable = lib.mkEnableOption "VPN Tailscale";

  config = lib.mkIf config.vabyz.features.vpn.enable {
    services.tailscale.enable = true;
  };
}
