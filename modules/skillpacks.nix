{ config, lib, pkgs, ... }:
let
  cfg = config.custom.vps;
  enabled = lib.concatStringsSep " " (
    lib.optional cfg.skillpacks.agent-skills.enable "agent-skills"
    ++ lib.optional cfg.skillpacks.security-audit.enable "security-audit"
    ++ lib.optional cfg.skillpacks.obsidian-skills.enable "obsidian-skills"
    ++ lib.optional cfg.skillpacks.elephant-goldfish.enable "elephant-goldfish"
    ++ lib.optional cfg.skillpacks.pstack.enable "pstack"
  );
  helper = pkgs.writeShellScript "vps-nixos-skillpacks" ''
    export PATH="${lib.makeBinPath [ pkgs.bash pkgs.coreutils pkgs.findutils pkgs.gnugrep pkgs.gnused pkgs.gawk pkgs.glibc.bin ]}:$PATH"
    export VPS_SKILLPACK_SHARE=/etc/vpssetup/skillpacks
    export VPS_ADMIN_HOME="/home/${cfg.adminUser}"
    export VPS_ADMIN_USER="${cfg.adminUser}"
    export VPS_ENABLED_SKILLPACKS="${enabled}"
    export VPS_VENDORED_LIB="${../lib/vps-vendored-skillpacks.sh}"
    export VPS_THIRDPARTY_LIB="${../lib/vps-thirdparty-skills.sh}"
    exec ${pkgs.bash}/bin/bash ${../lib/vps-nixos-skillpacks.sh}
  '';
in
{
  config = lib.mkMerge [
    {
      system.activationScripts.vpsSkillpacks = {
        deps = [ "users" ];
        text = ''
          ${helper}
        '';
      };
    }
    (lib.mkIf (enabled != "") {
      environment.etc."vpssetup/skillpacks/VERSIONS.tsv".source = ../skillpacks/VERSIONS.tsv;
    })
    (lib.mkIf cfg.skillpacks.agent-skills.enable {
      environment.etc."vpssetup/skillpacks/agent-skills".source = ../skillpacks/agent-skills;
    })
    (lib.mkIf cfg.skillpacks.security-audit.enable {
      environment.etc."vpssetup/skillpacks/security-audit".source = ../skillpacks/security-audit;
    })
    (lib.mkIf cfg.skillpacks.obsidian-skills.enable {
      environment.etc."vpssetup/skillpacks/obsidian-skills".source = ../skillpacks/obsidian-skills;
    })
    (lib.mkIf cfg.skillpacks.elephant-goldfish.enable {
      environment.etc."vpssetup/skillpacks/elephant-goldfish".source = ../skillpacks/elephant-goldfish;
    })
    (lib.mkIf cfg.skillpacks.pstack.enable {
      environment.etc."vpssetup/skillpacks/pstack".source = ../skillpacks/pstack;
    })
  ];
}
