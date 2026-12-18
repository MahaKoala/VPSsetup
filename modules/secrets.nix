# Derived from https://github.com/dreamsofcode-io/nixos-vps
# Copyright (c) 2026 Dreams of Code
# SPDX-License-Identifier: MIT
# Full license: ../LICENSES/nixos-vps-MIT.txt
#
# The encrypted file is optional so a fresh checkout still evaluates.
# `just bootstrap` creates secrets/<hostname>.json.
{ config, lib, pkgs, ... }:
let
  host = config.networking.hostName;
  rootEntries = builtins.readDir ../.;
  secretsPresent = rootEntries ? secrets && rootEntries.secrets == "directory";
  secretEntries = if secretsPresent then builtins.readDir ../secrets else { };
  secretName = "${host}.json";
  secretExists = secretEntries ? ${secretName} && secretEntries.${secretName} == "regular";
in
{
  config = lib.mkMerge [
    {
      sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
      environment.systemPackages = [ pkgs.sops pkgs.age pkgs.ssh-to-age ];
    }
    (lib.mkIf secretExists {
      sops.defaultSopsFile = ../secrets + "/${secretName}";
      sops.defaultSopsFormat = "json";
    })
  ];
}
