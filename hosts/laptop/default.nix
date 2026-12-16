# Réglages propres à « laptop » (rôles et fonctionnalités sont choisis dans settings.nix)
{ ... }:
{
  # Portable hybride : à activer une fois les bus ID relevés sur la machine
  # (`lspci -D | grep -E 'VGA|3D'`, puis 0000:01:00.0 → "PCI:1@0:0:0").
  # vabyz.hardware.nvidiaPrime = {
  #   enable = true;
  #   nvidiaBusId = "PCI:1@0:0:0";
  #   integratedBusId = "PCI:6@0:0:0";
  # };
}
