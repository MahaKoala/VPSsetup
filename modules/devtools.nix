{ config, lib, pkgs, ... }:
let
  cfg = config.custom.vps;
  node = pkgs.nodejs_22 or pkgs.nodejs_24 or pkgs.nodejs;
in
{
  config = lib.mkMerge [
    (lib.mkIf cfg.devtools.enable {
      environment.systemPackages = with pkgs; [
        git
        tmux
        starship
        eza
        bat
        fzf
        zoxide
        ripgrep
        fd
        gh
        lazygit
        jq
        node
        python3
        curl
        wget
        vim
        htop
        dnsutils
        rsync
        unzip
        gnupg
      ];

      programs.bash.interactiveShellInit = ''
        eval "$(${pkgs.starship}/bin/starship init bash)"
        eval "$(${pkgs.zoxide}/bin/zoxide init bash)"
      '';

      programs.fzf.fuzzyCompletion = true;
      programs.fzf.keybindings = true;
    })

    (lib.mkIf cfg.icsds.enable {
      environment.etc."vps/icsds".source = ../icsds;

      system.activationScripts.icsds = {
        deps = [ "users" ];
        text = ''
          target="/home/${cfg.adminUser}/icsds"
          ln -sfn /etc/vps/icsds "$target"
          chown -h ${cfg.adminUser}:users "$target" || true
        '';
      };
    })
  ];
}
