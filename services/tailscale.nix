# Derived from https://github.com/dreamsofcode-io/nixos-vps
# Copyright (c) 2026 Dreams of Code
# SPDX-License-Identifier: MIT
# Full license: ../LICENSES/nixos-vps-MIT.txt
{ config, lib, ... }:
let
  host = config.networking.hostName;
  rootEntries = builtins.readDir ../.;
  secretsPresent = rootEntries ? secrets && rootEntries.secrets == "directory";
  secretEntries = if secretsPresent then builtins.readDir ../secrets else { };
  secretName = "${host}.json";
  secretExists = secretEntries ? ${secretName} && secretEntries.${secretName} == "regular";
in
{
  config = lib.mkIf config.services.tailscale.enable {
    # Requires a tailscale-auth-key entry in the encrypted secrets file.
    sops.secrets.tailscale-auth-key = lib.mkIf secretExists {
      restartUnits = [ "tailscaled-autoconnect.service" ];
    };

    services.tailscale = {
      openFirewall = true;
      extraUpFlags = [ "--hostname=${config.networking.hostName}" ];
      extraSetFlags = [ "--hostname=${config.networking.hostName}" ];
    } // lib.optionalAttrs secretExists {
      authKeyFile = config.sops.secrets.tailscale-auth-key.path;
    };

    networking.firewall.checkReversePath = lib.mkDefault "loose";

    assertions = [
      {
        assertion = secretExists;
        message = "Tailscale is enabled. Run `just bootstrap` so secrets/${config.networking.hostName}.json exists, then add a tailscale-auth-key entry.";
      }
    ];
  };
}
