# Derived from https://github.com/dreamsofcode-io/nixos-vps
# Copyright (c) 2026 Dreams of Code
# SPDX-License-Identifier: MIT
# Full license: ../LICENSES/nixos-vps-MIT.txt
{ config, lib, ... }:
let
  cfg = config.services.cloudflared;
  secretName = "cloudflared-${cfg.tunnelId}.json";
in
{
  options.services.cloudflared.tunnelId = lib.mkOption {
    type = lib.types.str;
    default = "";
    description = "UUID of the Cloudflare Tunnel to run on this VPS.";
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.tunnelId != "";
        message = "Set services.cloudflared.tunnelId before enabling Cloudflare Tunnel.";
      }
      {
        assertion = config.sops.defaultSopsFile != null;
        message = "Cloudflare Tunnel is enabled. Run `just bootstrap` and add a cloudflared-<tunnelId>.json secret.";
      }
    ];

    # Store the tunnel credentials JSON under this SOPS secret name.
    sops.secrets.${secretName} = {
      restartUnits = [ "cloudflared-tunnel-${cfg.tunnelId}.service" ];
    };

    services.cloudflared.tunnels.${cfg.tunnelId} = {
      credentialsFile = config.sops.secrets.${secretName}.path;
      default = lib.mkDefault "http_status:404";
    };
  };
}
