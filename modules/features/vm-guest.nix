# desc: Guest additions VM (QEMU/SPICE, VMware, Hyper-V, Xen)
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features."vm-guest".enable =
    lib.mkEnableOption "Guest additions VM (QEMU/SPICE, VMware, Hyper-V, Xen)";

  config = lib.mkIf config.vabyz.features."vm-guest".enable {
    # VM guest additions to improve host-guest interaction
    services.spice-vdagentd.enable = true;
    services.qemuGuest.enable = true;
    virtualisation.vmware.guest.enable = pkgs.stdenv.hostPlatform.isx86;
    # https://github.com/torvalds/linux/blob/00b827f0cffa50abb6773ad4c34f4cd909dae1c8/drivers/hv/Kconfig#L7-L8
    virtualisation.hypervGuest.enable =
      pkgs.stdenv.hostPlatform.isx86 || pkgs.stdenv.hostPlatform.isAarch64;
    services.xe-guest-utilities.enable = pkgs.stdenv.hostPlatform.isx86;
    # xe-daemon échoue hors de Xen (KVM, VMware...) : ne le lancer que sous Xen
    systemd.services.xe-daemon.unitConfig.ConditionVirtualization = "xen";
    # The VirtualBox guest additions rely on an out-of-tree kernel module
    # which lags behind kernel releases, potentially causing broken builds.
    virtualisation.virtualbox.guest.enable = false;
  };
}
