# desc: Driver NVIDIA propriétaire (dernière version)
{ lib, config, ... }:
{
  options.vabyz.features.nvidia.enable =
    lib.mkEnableOption "Driver NVIDIA propriétaire (dernière version)";

  config = lib.mkIf config.vabyz.features.nvidia.enable {
    # Enable OpenGL
    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    environment.variables = {
      __GL_SHADER_DISK_CACHE_SIZE = "12000000000";
    };

    # Fix Nvidia 3000 Dec 2025
    boot.blacklistedKernelModules = [
      "nouveau"
      "nova_core"
    ];

    # Load nvidia driver for Xorg and Wayland
    services.xserver.videoDrivers = [ "nvidia" ];

    hardware.nvidia = {
      # Modesetting is required.
      modesetting.enable = true;

      # Nvidia power management. Experimental, and can cause sleep/suspend to fail.
      # Enable this if you have graphical corruption issues or application crashes after waking
      # up from sleep. This fixes it by saving the entire VRAM memory to /tmp/ instead
      # of just the bare essentials.
      powerManagement.enable = true;

      # Fine-grained power management. Turns off GPU when not in use.
      # Experimental and only works on modern Nvidia GPUs (Turing or newer).
      powerManagement.finegrained = false;

      # Use the NVidia open source kernel module (not to be confused with the
      # independent third-party "nouveau" open source driver).
      # Support is limited to the Turing and later architectures. Full list of
      # supported GPUs is at:
      # https://github.com/NVIDIA/open-gpu-kernel-modules#compatible-gpus
      # Only available from driver 515.43.04+
      open = true;

      # Enable the Nvidia settings menu,
      # accessible via `nvidia-settings`.
      nvidiaSettings = true;

      # Dernier driver packagé dans nixpkgs. Le kernel vient de nixpkgs-unstable
      # (cf. zen-kernel.nix), donc `nix flake update nixpkgs-unstable` suffit
      # pour récupérer les nouvelles versions, sans hash à gérer.
      # Autres choix : .production (branche LTS NVIDIA), .beta
      package = config.boot.kernelPackages.nvidiaPackages.latest;
    };
  };
}
