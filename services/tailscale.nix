# Derived from https://github.com/dreamsofcode-io/nixos-vps
# Copyright (c) 2026 Dreams of Code
# SPDX-License-Identifier: MIT
# Full license: ../LICENSES/nixos-vps-MIT.txt
{ config, lib, ... }:
{
  config = lib.mkIf config.services.tailscale.enable {
    # Requires a tailscale-auth-key entry in the encrypted secrets file.
    sops.secrets.tailscale-auth-key = {
      restartUnits = [ "tailscaled-autoconnect.service" ];
    };

    services.tailscale = {
      openFirewall = true;
      authKeyFile = config.sops.secrets.tailscale-auth-key.path;
      extraUpFlags = [ "--hostname=${config.networking.hostName}" ];
      extraSetFlags = [ "--hostname=${config.networking.hostName}" ];
    };

    networking.firewall.checkReversePath = lib.mkDefault "loose";

    assertions = [
      {
        assertion = config.sops.defaultSopsFile != null;
        message = "Tailscale is enabled. Run `just bootstrap` so secrets/${config.networking.hostName}.json exists, then add a tailscale-auth-key entry.";
      }
    ];
  };
}
