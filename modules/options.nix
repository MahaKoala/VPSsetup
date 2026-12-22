{ lib, ... }:
let
  address = lib.types.strMatching "[0-9A-Fa-f:.]+(/[0-9]+)?";
  hostname = lib.types.strMatching "[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?";
in
{
  options.custom.networking.access = lib.mkOption {
    type = lib.types.enum [ "public" "tailscale" ];
    default = "public";
    description = ''
      Public keeps SSH reachable on the public interface.
      Tailscale trusts the Tailscale interface and does not open host
      ports on other interfaces. Requires services.tailscale.enable.
    '';
  };

  options.custom.vps = {
    adminUser = lib.mkOption {
      type = lib.types.strMatching "[a-z_][a-z0-9_-]{0,31}";
      default = "admin";
      description = "Normal user that administers the VPS. Not root.";
    };

    ssh.mode = lib.mkOption {
      type = lib.types.enum [ "bootstrap" "locked" ];
      default = "bootstrap";
      description = ''
        bootstrap keeps root key login until a public-key login as
        adminUser is recorded. locked sets PermitRootLogin to no immediately.
      '';
    };

    ssh.port = lib.mkOption {
      type = lib.types.port;
      default = 22;
      description = "sshd listen port.";
    };

    ssh.passwordAuthentication = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Allow password authentication during the bootstrap window.
        Locked mode forces this off.
      '';
    };

    diskDevice = lib.mkOption {
      type = lib.types.strMatching "/dev/.+";
      default = "/dev/sda";
      description = "Whole disk nixos-anywhere repartitions on first install.";
    };

    firewall.allowedTCPPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [ ];
      description = "Extra public TCP ports. SSH is added separately.";
    };

    fail2ban.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the native fail2ban service.";
    };

    fail2ban.ignoreIP = lib.mkOption {
      type = lib.types.listOf address;
      default = [ ];
      description = "Permanent addresses fail2ban will not ban.";
    };

    fail2ban.temporaryIgnoreIP = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule {
        options = {
          address = lib.mkOption {
            type = address;
            description = "Address or CIDR to ignore until the given date.";
          };
          until = lib.mkOption {
            type = lib.types.strMatching "[[:digit:]]{4}-[[:digit:]]{2}-[[:digit:]]{2}";
            description = "UTC date (YYYY-MM-DD). The address is ignored while today is earlier.";
          };
        };
      });
      default = [ ];
      description = "Operator addresses that expire without a rebuild.";
    };

    fail2ban.ignoreHosts = lib.mkOption {
      type = lib.types.listOf hostname;
      default = [ "jump.mahakoala.net" ];
      description = ''
        DNS names whose current A/AAAA addresses fail2ban ignores.
        A PTR match also has to forward-resolve to the same address.
        Defaults to jump.mahakoala.net. Set the list empty to clear it.
      '';
    };

    autoUpgrade.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable system.autoUpgrade.";
    };

    autoUpgrade.allowReboot = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Allow the upgrade timer to reboot into a new kernel.";
    };

    autoUpgrade.dates = lib.mkOption {
      type = lib.types.str;
      default = "04:15";
      description = "systemd OnCalendar value for system.autoUpgrade.";
    };

    autoUpgrade.flake = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Flake URI passed to nixos-rebuild. Required when enable is true.";
    };

    autoUpgrade.upgradeInputs = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "When true, the timer updates flake inputs before switching.";
    };

    devtools.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install native developer and agent tooling.";
    };

    tuiTools.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Install native TUI tools: bmon, iftop, vnstat, bottom (btm),
        gping, and lsd. Also enables services.vnstat so counters are collected.
      '';
    };

    icsds.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Install the vendored ICSDS context under /etc/vps/icsds.";
    };

    skillpacks.source = lib.mkOption {
      type = lib.types.enum [ "vendored" "upstream" "upstream-latest" ];
      default = "vendored";
      description = ''
        Where enabled skillpacks are read from.
        vendored uses the dated copy in this repository and stays offline.
        upstream fetches each pack from its recorded upstream_url at the pinned upstream_commit.
        upstream-latest shallow-clones the provider default branch at activation time.
        Every mode places the full tree in /etc/vpssetup/skillpacks/<pack>
        and installs only lean skill directories into the admin harness folders.
      '';
    };

    skillpacks.agent-skills.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Install the vendored addyosmani/agent-skills tree. Off by default.
        The full upstream copy lands in /etc/vpssetup/skillpacks/agent-skills.
        Only skill directories are copied into the admin harness skill folders.
      '';
    };

    skillpacks.security-audit.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Install the vendored cloudflare/security-audit-skill tree. Off by default.
        The full upstream copy lands in /etc/vpssetup/skillpacks/security-audit.
        Only skill directories are copied into the admin harness skill folders.
      '';
    };

    skillpacks.obsidian-skills.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Install the vendored obsidianmd/obsidian-skills tree. Off by default.
        The full upstream copy lands in /etc/vpssetup/skillpacks/obsidian-skills.
        Only skill directories are copied into the admin harness skill folders.
      '';
    };

    skillpacks.elephant-goldfish.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Install the vendored google/elephant-goldfish-model tree. Off by default.
        The full upstream copy lands in /etc/vpssetup/skillpacks/elephant-goldfish.
        Only skill directories are copied into the admin harness skill folders.
      '';
    };

    skillpacks.pstack.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Install the vendored cursor/plugins pstack tree. Off by default.
        The full upstream copy lands in /etc/vpssetup/skillpacks/pstack.
        Only skill directories are copied into the admin harness skill folders.
      '';
    };
  };
}
