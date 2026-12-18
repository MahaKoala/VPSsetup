{ config, lib, pkgs, ... }:
let
  cfg = config.custom.vps;
  locked = cfg.ssh.mode == "locked";
  policyScript = pkgs.writeShellScript "ssh-access-policy" (
    builtins.readFile ../scripts/ssh-access-policy.sh
  );
  syncScript = pkgs.writeShellScript "fail2ban-sync-ignore" (
    builtins.readFile ../scripts/fail2ban-sync-ignore.sh
  );
  ignoreHostsScript = pkgs.writeShellScript "fail2ban-ignore-hosts" (
    builtins.readFile ../scripts/fail2ban-ignore-hosts.sh
  );

  localhost = [ "127.0.0.1/8" ] ++ lib.optional config.networking.enableIPv6 "::1";
  tailnet = [
    "100.64.0.0/10"
    "fd7a:115c:a1e0::/48"
  ];
  permanentIgnore = localhost
    ++ cfg.fail2ban.ignoreIP
    ++ lib.optionals config.services.tailscale.enable tailnet;

  permanentText = lib.concatMapStrings (ip: ip + "\n") permanentIgnore;
  temporaryText = lib.concatMapStrings (
    item: "${item.address} ${item.until}\n"
  ) cfg.fail2ban.temporaryIgnoreIP;
  hostsText = lib.concatMapStrings (host: host + "\n") cfg.fail2ban.ignoreHosts;

  passwordAuth = if locked then false else cfg.ssh.passwordAuthentication;
  permitRoot = if locked then "no" else "prohibit-password";
  allowUsers = if locked then [ cfg.adminUser ] else [ cfg.adminUser "root" ];
in
{
  config = {
    assertions = [
      {
        assertion = cfg.adminUser != "root";
        message = "custom.vps.adminUser must be a normal user. Root is only a bootstrap login.";
      }
      {
        assertion = !cfg.autoUpgrade.enable || (
          cfg.autoUpgrade.flake != null && cfg.autoUpgrade.flake != ""
        );
        message = "Set autoUpgrade.flake to a flake URI before enabling automatic upgrades.";
      }
    ];

    users.users.${cfg.adminUser} = {
      isNormalUser = true;
      description = "Admin account for VPS";
      extraGroups = [ "wheel" ];
    };

    users.users.root.openssh.authorizedKeys.keys = lib.mkIf (!locked) (
      config.users.users.${cfg.adminUser}.openssh.authorizedKeys.keys
    );

    security.sudo.wheelNeedsPassword = true;

    services.openssh = {
      enable = true;
      ports = [ cfg.ssh.port ];
      settings = {
        PermitRootLogin = permitRoot;
        PasswordAuthentication = if locked then lib.mkForce false else passwordAuth;
        KbdInteractiveAuthentication = false;
        PubkeyAuthentication = true;
        PermitEmptyPasswords = false;
        X11Forwarding = false;
        AllowUsers = allowUsers;
        MaxAuthTries = 4;
        LoginGraceTime = 20;
        ClientAliveInterval = 60;
        ClientAliveCountMax = 3;
      };
    };

    systemd.services.sshd.serviceConfig.ExecStart = lib.mkForce "${pkgs.openssh}/bin/sshd -D -f /run/sshd-vps/sshd_config";
    systemd.services.sshd.serviceConfig.ExecReload = lib.mkForce "${pkgs.coreutils}/bin/kill -HUP $MAINPID";
    systemd.services.sshd.after = [ "sshd-keygen.service" ];
    systemd.services.sshd.wants = [ "sshd-keygen.service" ];
    systemd.services.sshd.path = [ pkgs.openssh pkgs.coreutils ];
    systemd.services.sshd.preStart = lib.mkAfter ''
      install -d -m 0755 /run/sshd /run/sshd-vps /var/lib/vps
      VPS_SSH_MODE=${lib.escapeShellArg cfg.ssh.mode} \
      VPS_ADMIN_USER=${lib.escapeShellArg cfg.adminUser} \
      VPS_SSH_PORT=${toString cfg.ssh.port} \
      VPS_PASSWORD_AUTH=${if passwordAuth then "yes" else "no"} \
      VPS_BASE_SSHD_CONFIG=/etc/ssh/sshd_config \
      VPS_RUNTIME_SSHD_CONFIG=/run/sshd-vps/sshd_config \
      VPS_SENTINEL=/var/lib/vps/root-ssh-locked \
      VPS_SKIP_SSHD_RELOAD=1 \
      ${pkgs.bash}/bin/bash ${policyScript} apply
    '';

    systemd.services.vps-finalize-lockdown = lib.mkIf (!locked) {
      description = "Lock root SSH after an admin public-key login";
      wants = [ "sshd.service" ];
      after = [ "sshd.service" ];
      serviceConfig.Type = "oneshot";
      path = [ pkgs.openssh pkgs.coreutils config.systemd.package ];
      script = ''
        VPS_SSH_MODE=${lib.escapeShellArg cfg.ssh.mode} \
        VPS_ADMIN_USER=${lib.escapeShellArg cfg.adminUser} \
        VPS_SSH_PORT=${toString cfg.ssh.port} \
        VPS_PASSWORD_AUTH=${if passwordAuth then "yes" else "no"} \
        VPS_BASE_SSHD_CONFIG=/etc/ssh/sshd_config \
        VPS_RUNTIME_SSHD_CONFIG=/run/sshd-vps/sshd_config \
        VPS_SENTINEL=/var/lib/vps/root-ssh-locked \
        ${pkgs.bash}/bin/bash ${policyScript} finalize
      '';
    };

    systemd.timers.vps-finalize-lockdown = lib.mkIf (!locked) {
      description = "Watch for an admin public-key login, then lock root SSH";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "1min";
        OnUnitActiveSec = "1min";
        Persistent = true;
      };
    };

    environment.systemPackages = [
      (pkgs.writeShellScriptBin "vps-ssh-access-policy" ''
        exec ${pkgs.bash}/bin/bash ${policyScript} "$@"
      '')
    ];

    services.fail2ban = {
      enable = cfg.fail2ban.enable;
      ignoreIP = permanentIgnore;
      bantime = "1h";
      maxretry = 5;
    };

    services.fail2ban.jails.sshd.settings.ignorecommand = lib.mkIf (
      cfg.fail2ban.enable && cfg.fail2ban.ignoreHosts != [ ]
    ) "${ignoreHostsScript} <ip>";

    services.fail2ban.extraPackages = lib.mkIf cfg.fail2ban.enable [
      pkgs.coreutils
      (pkgs.glibc.bin or pkgs.glibc)
      pkgs.python3
    ];

    environment.etc."vps/fail2ban-permanent.txt" = lib.mkIf cfg.fail2ban.enable {
      text = permanentText;
    };
    environment.etc."vps/fail2ban-temporary.txt" = lib.mkIf cfg.fail2ban.enable {
      text = temporaryText;
    };
    environment.etc."vps/fail2ban-ignore-hosts" = lib.mkIf cfg.fail2ban.enable {
      text = hostsText;
    };

    systemd.services.vps-fail2ban-ignore = lib.mkIf cfg.fail2ban.enable {
      description = "Expire temporary fail2ban ignore addresses";
      after = [ "fail2ban.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig.Type = "oneshot";
      path = [ pkgs.fail2ban pkgs.coreutils ];
      script = ''
        VPS_F2B_PERMANENT=/etc/vps/fail2ban-permanent.txt \
        VPS_F2B_TEMPORARY=/etc/vps/fail2ban-temporary.txt \
        VPS_F2B_JAIL_DROPIN=/etc/fail2ban/jail.d/99-vps-temporary.conf \
        ${pkgs.bash}/bin/bash ${syncScript}
      '';
    };

    systemd.timers.vps-fail2ban-ignore = lib.mkIf cfg.fail2ban.enable {
      description = "Refresh temporary fail2ban ignore addresses";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
      };
    };

    system.autoUpgrade = {
      enable = cfg.autoUpgrade.enable;
      allowReboot = cfg.autoUpgrade.allowReboot;
      dates = cfg.autoUpgrade.dates;
      randomizedDelaySec = "30min";
      operation = "switch";
      flake = cfg.autoUpgrade.flake;
      upgrade = cfg.autoUpgrade.upgradeInputs;
      persistent = true;
    };
  };
}
