{ config, lib, pkgs, ... }:
let
  cfg = config.custom.vps;
  source = cfg.skillpacks.source;
  vendored = source == "vendored";
  enabled = lib.concatStringsSep " " (
    lib.optional cfg.skillpacks.agent-skills.enable "agent-skills"
    ++ lib.optional cfg.skillpacks.security-audit.enable "security-audit"
    ++ lib.optional cfg.skillpacks.obsidian-skills.enable "obsidian-skills"
    ++ lib.optional cfg.skillpacks.elephant-goldfish.enable "elephant-goldfish"
    ++ lib.optional cfg.skillpacks.pstack.enable "pstack"
  );
  helper = pkgs.writeShellScript "vps-nixos-skillpacks" ''
    export PATH="${lib.makeBinPath [ pkgs.bash pkgs.coreutils pkgs.findutils pkgs.gnugrep pkgs.gnused pkgs.gawk pkgs.glibc.bin pkgs.git pkgs.gnutar pkgs.gzip ]}:$PATH"
    export GIT_SSL_CAINFO="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
    export SSL_CERT_FILE="$GIT_SSL_CAINFO"
    export VPS_SKILLPACK_SHARE=/etc/vpssetup/skillpacks
    export VPS_SKILLPACK_VERSIONS=/etc/vpssetup/skillpacks/VERSIONS.tsv
    export VPS_SKILLPACK_SOURCE="${source}"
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
    (lib.mkIf (vendored && cfg.skillpacks.agent-skills.enable) {
      environment.etc."vpssetup/skillpacks/agent-skills".source = ../skillpacks/agent-skills;
    })
    (lib.mkIf (vendored && cfg.skillpacks.security-audit.enable) {
      environment.etc."vpssetup/skillpacks/security-audit".source = ../skillpacks/security-audit;
    })
    (lib.mkIf (vendored && cfg.skillpacks.obsidian-skills.enable) {
      environment.etc."vpssetup/skillpacks/obsidian-skills".source = ../skillpacks/obsidian-skills;
    })
    (lib.mkIf (vendored && cfg.skillpacks.elephant-goldfish.enable) {
      environment.etc."vpssetup/skillpacks/elephant-goldfish".source = ../skillpacks/elephant-goldfish;
    })
    (lib.mkIf (vendored && cfg.skillpacks.pstack.enable) {
      environment.etc."vpssetup/skillpacks/pstack".source = ../skillpacks/pstack;
    })
  ];
}
