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
    # Redirection USB vers les VM (clés, manettes...) depuis virt-manager
    virtualisation.spiceUSBRedirection.enable = true;

    programs = {
      virt-manager.enable = true;
    };

    # Le réseau NAT « default » de libvirt est inactif par défaut :
    # sans lui, les VM de virt-manager refusent de démarrer.
    systemd.services.libvirt-default-network = {
      description = "Active le réseau default de libvirt";
      after = [ "libvirtd.service" ];
      requires = [ "libvirtd.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      path = [ pkgs.libvirt ];
      script = ''
        virsh -c qemu:///system net-autostart default
        virsh -c qemu:///system net-info default | grep -q 'Active: *yes' ||
          virsh -c qemu:///system net-start default
      '';
    };

    environment.systemPackages = with pkgs; [
      qemu_kvm
      quickemu
    ];
  };
}
