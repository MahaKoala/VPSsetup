# Derived from https://github.com/dreamsofcode-io/nixos-vps
# Copyright (c) 2026 Dreams of Code
# SPDX-License-Identifier: MIT
# Full license: ./LICENSES/nixos-vps-MIT.txt
{
  description = "Declarative NixOS VPS setup";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
  inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, sops-nix, disko, ... }:
  let
    pick = set: name: default: if set ? ${name} then set.${name} else default;
    mkVps = settings: extraModules:
      let
        ssh = pick settings "ssh" { };
        cloudflared = pick settings "cloudflared" { };
        tailscale = pick settings "tailscale" { };
        firewall = pick settings "firewall" { };
        fail2ban = pick settings "fail2ban" { };
        autoUpgrade = pick settings "autoUpgrade" { };
        devtools = pick settings "devtools" { };
        tuiTools = pick settings "tuiTools" { };
        icsds = pick settings "icsds" { };
        skillpacks = pick settings "skillpacks" { };
        agentSkills = pick skillpacks "agent-skills" { };
        securityAudit = pick skillpacks "security-audit" { };
        obsidianSkills = pick skillpacks "obsidian-skills" { };
        elephantGoldfish = pick skillpacks "elephant-goldfish" { };
        pstack = pick skillpacks "pstack" { };
        adminUser = pick settings "adminUser" "admin";
      in
      nixpkgs.lib.nixosSystem {
        system = pick settings "system" "x86_64-linux";
        modules = [
          disko.nixosModules.disko
          sops-nix.nixosModules.sops
          ({ lib, ... }: {
            networking.hostName = lib.mkDefault (pick settings "hostname" "vps");
            custom.vps.adminUser = lib.mkDefault adminUser;
            custom.vps.diskDevice = lib.mkDefault (pick settings "diskDevice" "/dev/sda");
            custom.vps.ssh.mode = lib.mkDefault (pick ssh "mode" "bootstrap");
            custom.vps.ssh.port = lib.mkDefault (pick ssh "port" 22);
            custom.vps.ssh.passwordAuthentication = lib.mkDefault (pick ssh "passwordAuthentication" false);
            custom.networking.access = lib.mkDefault (pick settings "access" "public");
            custom.vps.firewall.allowedTCPPorts = lib.mkDefault (pick firewall "allowedTCPPorts" [ ]);
            custom.vps.fail2ban.enable = lib.mkDefault (pick fail2ban "enable" true);
            custom.vps.fail2ban.ignoreIP = lib.mkDefault (pick fail2ban "ignoreIP" [ ]);
            custom.vps.fail2ban.temporaryIgnoreIP = lib.mkDefault (pick fail2ban "temporaryIgnoreIP" [ ]);
            custom.vps.fail2ban.ignoreHosts = lib.mkDefault (pick fail2ban "ignoreHosts" [ "jump.mahakoala.net" ]);
            custom.vps.autoUpgrade.enable = lib.mkDefault (pick autoUpgrade "enable" false);
            custom.vps.autoUpgrade.allowReboot = lib.mkDefault (pick autoUpgrade "allowReboot" false);
            custom.vps.autoUpgrade.dates = lib.mkDefault (pick autoUpgrade "dates" "04:15");
            custom.vps.autoUpgrade.flake = lib.mkDefault (pick autoUpgrade "flake" null);
            custom.vps.autoUpgrade.upgradeInputs = lib.mkDefault (pick autoUpgrade "upgradeInputs" false);
            custom.vps.devtools.enable = lib.mkDefault (pick devtools "enable" true);
            custom.vps.tuiTools.enable = lib.mkDefault (pick tuiTools "enable" true);
            custom.vps.icsds.enable = lib.mkDefault (pick icsds "enable" false);
            custom.vps.skillpacks.source = lib.mkDefault (pick skillpacks "source" "vendored");
            custom.vps.skillpacks.agent-skills.enable = lib.mkDefault (pick agentSkills "enable" false);
            custom.vps.skillpacks.security-audit.enable = lib.mkDefault (pick securityAudit "enable" false);
            custom.vps.skillpacks.obsidian-skills.enable = lib.mkDefault (pick obsidianSkills "enable" false);
            custom.vps.skillpacks.elephant-goldfish.enable = lib.mkDefault (pick elephantGoldfish "enable" false);
            custom.vps.skillpacks.pstack.enable = lib.mkDefault (pick pstack "enable" false);
            services.tailscale.enable = lib.mkDefault (pick tailscale "enable" true);
            services.cloudflared.enable = lib.mkDefault (pick cloudflared "enable" false);
            services.cloudflared.tunnelId = lib.mkDefault (pick cloudflared "tunnelId" "");
            users.users.${adminUser} = {
              openssh.authorizedKeys.keys = lib.mkDefault (pick settings "sshKeys" [ ]);
              hashedPassword = lib.mkDefault (pick settings "hashedPassword" "");
            };
          })
          ./configuration.nix
        ] ++ extraModules;
      };
  in
  {
    nixosConfigurations = {
      vps = mkVps (import ./settings.nix) [ ];
      # Copy settings.nix to hosts/vps2.nix for another server:
      # vps2 = mkVps (import ./hosts/vps2.nix) [ { time.timeZone = "Europe/London"; } ];
    };
  };
}
