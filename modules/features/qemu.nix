# desc: Virtualisation : libvirt, virt-manager, quickemu
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.vabyz.features.qemu.enable =
    lib.mkEnableOption "Virtualisation : libvirt, virt-manager, quickemu";

  config = lib.mkIf config.vabyz.features.qemu.enable {
    virtualisation.libvirtd.enable = true;
    programs = {
      virt-manager.enable = true;
    };

    environment.systemPackages = with pkgs; [
      qemu_kvm
      quickemu
    ];
  };
}
