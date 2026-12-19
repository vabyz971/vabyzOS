{
  pkgs,
  lib,
  config,
  osConfig,
  ...
}:
{

  home.packages = with pkgs; [
    eza
  ];

  programs.zsh = {
    enable = true;
    enableCompletion = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    initContent = ''
      fastfetch
    '';
    history = {
      size = 10000;
      path = "${config.xdg.dataHome}/zsh/history";
    };

    oh-my-zsh = {
      enable = true;
      plugins = [ "git" ];
    };

    shellAliases = {
      ll = "eza -la --icons --git";
      lt = "eza --tree --level=2";
      c = "clear";
      vupgrade = "
      cd ~/vabyzOS/
      nix flake update
      nh os switch .#${osConfig.vabyz.host.name}";
      vupdate = "nh os switch ~/vabyzOS#${osConfig.vabyz.host.name}";
      vgens = "nh os info";
      vcheck = "nix flake check";
      # VM de test de la machine « vm » (mot de passe : test), disque dans ~/.cache/vabyzos
      vvm = "mkdir -p $HOME/.cache/vabyzos && NIX_DISK_IMAGE=$HOME/.cache/vabyzos/vm.qcow2 nix run ~/vabyzOS#nixosConfigurations.vm.config.system.build.vm";
      vboot = "nh os boot ~/vabyzOS#${osConfig.vabyz.host.name}";
      vtest = "nh os test ~/vabyzOS#${osConfig.vabyz.host.name}";
      vgc = "nix store gc";
      vhelp = "
      echo '## Liste les commandes disponibles ##'
      echo '# vupdate : Applique les changements'
      echo '# vupgrade : Met à jour le système'
      echo '# vhelp : Affiche cette liste'
      echo '# vgc : Garbage collect du store Nix'
      echo '# vcheck : Valide le flake'
      echo '# vvm : Lance la VM de test (mot de passe : test)'
      echo '# vboot : Applique au prochain démarrage'
      echo '# vgens : Liste les générations du système'
      echo '# vtest : Applique sans créer de génération'
      echo '# vabyz status : État de toutes les machines du parc'
      ";
    };

    plugins = [
      {
        name = "powerlevel10k";
        src = pkgs.zsh-powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
      {
        name = "powerlevel10k-config";
        src = lib.cleanSource ./config;
        file = ".p10k.zsh";
      }
    ];
  };
}
