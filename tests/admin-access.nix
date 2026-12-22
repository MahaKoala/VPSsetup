# Run without building Linux packages:
# nix eval --impure --json --expr 'import ./tests/admin-access.nix { flake = builtins.getFlake ("path:" + toString ./.); }'
#
# Assertion checks follow tests/admin-access.nix from
# https://github.com/dreamsofcode-io/nixos-vps (MIT). See ../LICENSES/nixos-vps-MIT.txt.
{ flake }:
let
  lib = flake.inputs.nixpkgs.lib;
  validHash = "$6$test$test";
  validKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA test";
  eval = extra: (flake.nixosConfigurations.vps.extendModules { modules = extra; }).config;
  base = flake.nixosConfigurations.vps.config;
  adminUser = base.custom.vps.adminUser;
  publicLogin = user: hash: keys: [
    {
      services.tailscale.enable = lib.mkForce false;
      services.cloudflared.enable = lib.mkForce false;
      custom.networking.access = lib.mkForce "public";
      users.users.${user} = {
        hashedPassword = lib.mkForce hash;
        openssh.authorizedKeys.keys = lib.mkForce keys;
      };
    }
  ];
  withLogin = hash: keys: eval (publicLogin adminUser hash keys);
  failed = cfg: lib.any (item: !item.assertion) cfg.assertions;
  names = map lib.getName base.environment.systemPackages;
  expect = [
    "git" "tmux" "starship" "eza" "bat" "fzf" "zoxide" "ripgrep" "fd"
    "gh" "lazygit" "jq" "python3" "nodejs"
  ];
  tuiTools = [ "bmon" "iftop" "vnstat" "bottom" "gping" "lsd" ];
  tuiOff = eval (publicLogin adminUser validHash [ validKey ] ++ [{
    custom.vps.tuiTools.enable = lib.mkForce false;
  }]);
  tuiOffNames = map lib.getName tuiOff.environment.systemPackages;
  locked = eval [{ custom.vps.ssh.mode = lib.mkForce "locked"; }];
  tailnet = eval [{
    services.tailscale.enable = lib.mkForce true;
    custom.networking.access = lib.mkForce "tailscale";
  }];
  tailnetOnlyAccess = eval [{
    services.tailscale.enable = lib.mkForce false;
    custom.networking.access = lib.mkForce "tailscale";
  }];
  upgrades = eval [{
    custom.vps.autoUpgrade.enable = lib.mkForce true;
    custom.vps.autoUpgrade.flake = lib.mkForce "github:example/vpssetup/main-nixos#vps";
    custom.vps.autoUpgrade.allowReboot = lib.mkForce false;
  }];
  icsds = eval [{ custom.vps.icsds.enable = lib.mkForce true; }];
  skillpackEnable = {
    custom.vps.skillpacks.agent-skills.enable = lib.mkForce true;
    custom.vps.skillpacks.security-audit.enable = lib.mkForce true;
    custom.vps.skillpacks.obsidian-skills.enable = lib.mkForce true;
    custom.vps.skillpacks.elephant-goldfish.enable = lib.mkForce true;
    custom.vps.skillpacks.pstack.enable = lib.mkForce true;
  };
  skillpackLogin = publicLogin adminUser validHash [ validKey ];
  skillpacks = eval (skillpackLogin ++ [ skillpackEnable ]);
  skillpacksUpstream = eval (skillpackLogin ++ [ skillpackEnable {
    custom.vps.skillpacks.source = lib.mkForce "upstream";
  } ]);
  skillpacksLatest = eval (skillpackLogin ++ [ skillpackEnable {
    custom.vps.skillpacks.source = lib.mkForce "upstream-latest";
  } ]);
  jump = eval [{ custom.vps.fail2ban.ignoreHosts = [ "jump.mahakoala.net" ]; }];
  temporary = eval [{
    custom.vps.fail2ban.temporaryIgnoreIP = [{
      address = "203.0.113.50";
      until = "2027-03-15";
    }];
  }];
  optedOut = eval (publicLogin adminUser validHash [ validKey ] ++ [{
    services.tailscale.enable = lib.mkForce false;
    custom.vps.fail2ban.ignoreHosts = lib.mkForce [ ];
  }]);
  valid = withLogin validHash [ validKey ];
  results = {
    adminTrusted = builtins.elem adminUser base.nix.settings.trusted-users;
    rootTrusted = builtins.elem "root" base.nix.settings.trusted-users;
    signaturesRequired = base.nix.settings.require-sigs or true;
    configured = (builtins.tryEval valid.system.build.toplevel.drvPath).success;
    missingPassword = failed (withLogin null [ validKey ]);
    emptyPassword = failed (withLogin "" [ validKey ]);
    blankPassword = failed (withLogin "   " [ validKey ]);
    lockedPassword = failed (withLogin "!" [ validKey ]);
    missingKeys = failed (withLogin validHash [ ]);
    emptyKey = failed (withLogin validHash [ "" ]);
    blankKey = failed (withLogin validHash [ "   " ]);
    bothMissing = failed (withLogin "" [ ]);
    bootstrapRoot = base.services.openssh.settings.PermitRootLogin == "prohibit-password";
    bootstrapPasswordOff = base.services.openssh.settings.PasswordAuthentication == false;
    bootstrapAllowsRoot = builtins.elem "root" base.services.openssh.settings.AllowUsers;
    lockedRoot = locked.services.openssh.settings.PermitRootLogin == "no";
    lockedPasswordOff = locked.services.openssh.settings.PasswordAuthentication == false;
    lockedDropsRoot = !(builtins.elem "root" locked.services.openssh.settings.AllowUsers);
    firewallOn = base.networking.firewall.enable;
    sshPortOpen = builtins.elem 22 base.networking.firewall.allowedTCPPorts;
    fail2banOn = base.services.fail2ban.enable;
    tailscaleDefault = base.services.tailscale.enable;
    tailnetIgnored = builtins.elem "100.64.0.0/10" tailnet.services.fail2ban.ignoreIP
      && builtins.elem "fd7a:115c:a1e0::/48" tailnet.services.fail2ban.ignoreIP;
    defaultTailnetIgnored = builtins.elem "100.64.0.0/10" base.services.fail2ban.ignoreIP
      && builtins.elem "fd7a:115c:a1e0::/48" base.services.fail2ban.ignoreIP;
    publicOmitsTailnet = !(builtins.elem "100.64.0.0/10" optedOut.services.fail2ban.ignoreIP)
      && !(builtins.elem "fd7a:115c:a1e0::/48" optedOut.services.fail2ban.ignoreIP);
    tailnetFirewall = tailnet.networking.firewall.allowedTCPPorts == [ ]
      && builtins.elem "tailscale0" tailnet.networking.firewall.trustedInterfaces;
    tailnetAccessRequiresService = failed tailnetOnlyAccess;
    autoUpgradeWired = upgrades.system.autoUpgrade.enable
      && upgrades.system.autoUpgrade.flake == "github:example/vpssetup/main-nixos#vps"
      && upgrades.system.autoUpgrade.allowReboot == false;
    icsdsInstalled = icsds.environment.etc ? "vps/icsds";
    icsdsOffByDefault = !(base.environment.etc ? "vps/icsds");
    skillpacksOffByDefault = !(base.environment.etc ? "vpssetup/skillpacks/agent-skills")
      && !(base.environment.etc ? "vpssetup/skillpacks/security-audit")
      && !(base.environment.etc ? "vpssetup/skillpacks/obsidian-skills")
      && !(base.environment.etc ? "vpssetup/skillpacks/elephant-goldfish")
      && !(base.environment.etc ? "vpssetup/skillpacks/pstack");
    skillpacksInstalled = skillpacks.environment.etc ? "vpssetup/skillpacks/agent-skills"
      && skillpacks.environment.etc ? "vpssetup/skillpacks/security-audit"
      && skillpacks.environment.etc ? "vpssetup/skillpacks/obsidian-skills"
      && skillpacks.environment.etc ? "vpssetup/skillpacks/elephant-goldfish"
      && skillpacks.environment.etc ? "vpssetup/skillpacks/pstack"
      && skillpacks.environment.etc ? "vpssetup/skillpacks/VERSIONS.tsv";
    skillpacksSourceDefault = base.custom.vps.skillpacks.source == "vendored";
    skillpacksVendoredEval = (builtins.tryEval skillpacks.system.build.toplevel.drvPath).success
      && skillpacks.custom.vps.skillpacks.source == "vendored";
    skillpacksUpstreamEval = (builtins.tryEval skillpacksUpstream.system.build.toplevel.drvPath).success
      && skillpacksUpstream.custom.vps.skillpacks.source == "upstream"
      && skillpacksUpstream.environment.etc ? "vpssetup/skillpacks/VERSIONS.tsv"
      && !(skillpacksUpstream.environment.etc ? "vpssetup/skillpacks/agent-skills")
      && !(skillpacksUpstream.environment.etc ? "vpssetup/skillpacks/pstack");
    skillpacksLatestEval = (builtins.tryEval skillpacksLatest.system.build.toplevel.drvPath).success
      && skillpacksLatest.custom.vps.skillpacks.source == "upstream-latest"
      && skillpacksLatest.environment.etc ? "vpssetup/skillpacks/VERSIONS.tsv"
      && !(skillpacksLatest.environment.etc ? "vpssetup/skillpacks/security-audit");
    defaultJumpHost = base.environment.etc."vps/fail2ban-ignore-hosts".text
      == "jump.mahakoala.net\n";
    jumpHostRecorded = jump.environment.etc."vps/fail2ban-ignore-hosts".text
      == "jump.mahakoala.net\n";
    temporaryRecorded = lib.hasInfix "203.0.113.50 2027-03-15"
      temporary.environment.etc."vps/fail2ban-temporary.txt".text;
    tailscaleOptOut = optedOut.services.tailscale.enable == false;
    ignoreHostsOptOut = optedOut.environment.etc."vps/fail2ban-ignore-hosts".text == ""
      && !(optedOut.services.fail2ban.jails.sshd.settings ? ignorecommand);
    optOutBuilds = (builtins.tryEval optedOut.system.build.toplevel.drvPath).success;
    configuredAdminAllowed = builtins.elem adminUser base.services.openssh.settings.AllowUsers;
    shellInit = lib.hasInfix "starship init bash" base.programs.bash.interactiveShellInit;
    packages = lib.all (name: builtins.elem name names) expect;
    tuiToolsDefault = lib.all (name: builtins.elem name names) tuiTools;
    vnstatCollects = base.services.vnstat.enable == true;
    tuiToolsOptOut = lib.all (name: !(builtins.elem name tuiOffNames)) tuiTools;
    vnstatOptOut = tuiOff.services.vnstat.enable == false;
    tuiOptOutBuilds = (builtins.tryEval tuiOff.system.build.toplevel.drvPath).success;
    dockerOff = base.virtualisation.docker.enable == false;
    podmanOff = base.virtualisation.podman.enable == false;
    k3sOff = base.services.k3s.enable == false;
  };
  missingPackages = lib.filter (name: !(builtins.elem name names)) expect;
in
{
  inherit results missingPackages;
  ok = lib.all (item: item) (builtins.attrValues results);
}
