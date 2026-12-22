# Public template. Replace the placeholders before deploying.
# Do not commit real addresses, keys, or passwords.
{
  hostname = "vps";

  # Normal user that owns the host after the bootstrap window.
  adminUser = "admin";

  # "x86_64-linux" or "aarch64-linux".
  system = "x86_64-linux";

  sshKeys = [
    # "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAI... you@example"
  ];

  # Generate with: nix run nixpkgs#mkpasswd -- --method=yescrypt
  hashedPassword = "";

  # "bootstrap" keeps root key login until the admin user has logged in
  # with a public key. "locked" refuses root login immediately.
  ssh = {
    mode = "bootstrap";
    port = 22;
    # Honored only while root login is still open. Locked mode forces false.
    passwordAuthentication = false;
  };

  # "public" opens SSH on the public interface.
  # "tailscale" requires tailscale.enable and trusts only the tailnet NIC.
  access = "public";

  # Disk nixos-anywhere repartitions. Confirm with lsblk before install.
  # Hetzner Cloud and Linode are often /dev/sda. DigitalOcean and Vultr are
  # often /dev/vda. OVH may be /dev/sda or /dev/nvme0n1.
  diskDevice = "/dev/sda";

  # Tailscale is on by default. Set false to opt out.
  # Enabling Tailscale requires `just bootstrap` and a tailscale-auth-key
  # in secrets/<hostname>.json before deploy.
  tailscale.enable = true;

  cloudflared = {
    enable = false;
    tunnelId = "";
  };

  firewall.allowedTCPPorts = [
    # 80
    # 443
  ];

  fail2ban = {
    enable = true;
    # Permanent ignore list, added to localhost. Documentation ranges only.
    ignoreIP = [
      # "203.0.113.10"
    ];
    # Dropped after `until` (YYYY-MM-DD, UTC, exclusive). The address is
    # ignored while today's date is strictly earlier than `until`.
    temporaryIgnoreIP = [
      # { address = "203.0.113.50"; until = "2027-03-15"; }
    ];
    # Hostnames whose current A/AAAA addresses are ignored. A PTR counts
    # only when that name also forward-resolves to the same address.
    # Default matches the Ubuntu installer jump host. Replace the name,
    # add more hosts, or set ignoreHosts = [ ] to clear the allow-list.
    ignoreHosts = [
      "jump.mahakoala.net"
    ];
  };

  autoUpgrade = {
    enable = false;
    allowReboot = false;
    dates = "04:15";
    # Example: "github:example/vpssetup/main-nixos#vps"
    flake = null;
    # false rebuilds the locked inputs. true updates flake inputs first.
    upgradeInputs = false;
  };

  devtools.enable = true;

  # Native TUI tools: bmon, iftop, vnstat, bottom (btm), gping, and lsd.
  # false omits those packages and leaves services.vnstat off.
  tuiTools.enable = true;

  # Copy the vendored icsds/ tree to /etc/vps/icsds and ~/icsds.
  icsds.enable = false;

  # Optional skillpacks. All five stay off until you enable one.
  # Pins match skillpacks/VERSIONS.tsv. Enabling a pack places the full
  # tree in /etc/vpssetup/skillpacks/<pack> and installs only lean skill
  # directories into the admin harness skill folders.
  # source:
  #   "vendored"         dated copy in this repository (default, offline)
  #   "upstream"         provider URL at the pinned upstream_commit
  #   "upstream-latest"  provider default branch at activation time
  skillpacks = {
    source = "vendored";
    agent-skills.enable = false;
    security-audit.enable = false;
    obsidian-skills.enable = false;
    elephant-goldfish.enable = false;
    pstack.enable = false;
  };
}
