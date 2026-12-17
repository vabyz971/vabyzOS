# desc: VPN du parc (Tailscale vers le Headscale du homelab)
# La configuration du client est dans modules/network/vpn-client.nix.
{ lib, ... }:
{
  options.vabyz.features.vpn.enable = lib.mkEnableOption "VPN du parc (Tailscale vers Headscale)";
}
