# Matériel : processeur et carte graphique, déclarés dans hosts/<nom>/settings.nix
# (install.sh les détecte). hardware.nix reste le fichier généré par nixos-generate-config.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types mkDefault;
  cfg = config.vabyz.hardware;
  redistributable = config.hardware.enableRedistributableFirmware;
in
{
  options.vabyz.hardware = {
    cpu = mkOption {
      type = types.enum [
        "amd"
        "intel"
        "other"
      ];
      default = "other";
      description = "Fabricant du processeur (active le microcode).";
    };

    gpu = mkOption {
      type = types.enum [
        "nvidia"
        "amd"
        "intel"
        "none"
      ];
      default = "none";
      description = "Carte graphique principale.";
    };

    # Portable hybride (GPU intégré + NVIDIA) : écran sur l'intégré, NVIDIA à la demande.
    # Bus ID : `lspci -D | grep -E 'VGA|3D'`, puis 0000:01:00.0 → "PCI:1@0:0:0".
    nvidiaPrime = {
      enable = lib.mkEnableOption "NVIDIA PRIME en mode décharge (portable hybride)";
      nvidiaBusId = mkOption {
        type = types.str;
        default = "";
        example = "PCI:1@0:0:0";
      };
      integratedBusId = mkOption {
        type = types.str;
        default = "";
        example = "PCI:6@0:0:0";
        description = "Bus ID du GPU intégré (AMD ou Intel, selon vabyz.hardware.cpu).";
      };
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.cpu == "amd") {
      hardware.cpu.amd.updateMicrocode = mkDefault redistributable;
    })
    (lib.mkIf (cfg.cpu == "intel") {
      hardware.cpu.intel.updateMicrocode = mkDefault redistributable;
    })

    (lib.mkIf (cfg.gpu == "nvidia") {
      vabyz.features.nvidia.enable = mkDefault true;
    })

    (lib.mkIf (cfg.gpu == "amd" || cfg.gpu == "intel") {
      hardware.graphics.enable = true;
    })

    # Décodage vidéo matériel (VA-API) sur GPU Intel
    (lib.mkIf (cfg.gpu == "intel") {
      hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
    })

    (lib.mkIf cfg.nvidiaPrime.enable {
      assertions = [
        {
          assertion = cfg.gpu == "nvidia" && cfg.nvidiaPrime.nvidiaBusId != "";
          message = "vabyz.hardware.nvidiaPrime : gpu doit valoir \"nvidia\" et nvidiaBusId être renseigné.";
        }
      ];
      hardware.nvidia.prime = {
        offload = {
          enable = true;
          enableOffloadCmd = true; # commande nvidia-offload <programme>
        };
        nvidiaBusId = cfg.nvidiaPrime.nvidiaBusId;
        amdgpuBusId = lib.mkIf (cfg.cpu == "amd") cfg.nvidiaPrime.integratedBusId;
        intelBusId = lib.mkIf (cfg.cpu == "intel") cfg.nvidiaPrime.integratedBusId;
      };
    })
  ];
}
