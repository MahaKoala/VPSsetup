# Firewall policy. The tailnet-only branch follows the access switch in
# https://github.com/dreamsofcode-io/nixos-vps (MIT). See ../LICENSES/nixos-vps-MIT.txt.
{ config, lib, ... }:
let
  cfg = config.custom.vps;
  tailnet = config.custom.networking.access == "tailscale";
in
{
  config = lib.mkMerge [
    {
      networking.firewall = {
        enable = true;
        allowedTCPPorts = [ cfg.ssh.port ] ++ cfg.firewall.allowedTCPPorts;
        allowedUDPPorts = lib.optionals config.services.tailscale.enable [
          config.services.tailscale.port
        ];
        trustedInterfaces = lib.optionals config.services.tailscale.enable [
          config.services.tailscale.interfaceName
        ];
        allowPing = true;
      };

      services.openssh.openFirewall = true;
    }

    (lib.mkIf tailnet {
      assertions = [
        {
          assertion = config.services.tailscale.enable;
          message = "custom.networking.access = tailscale requires services.tailscale.enable = true.";
        }
      ];

      services.openssh.openFirewall = lib.mkForce false;

      networking.firewall = {
        enable = lib.mkForce true;
        allowedTCPPorts = lib.mkForce [ ];
        allowedTCPPortRanges = lib.mkForce [ ];
        allowedUDPPorts = lib.mkForce [ config.services.tailscale.port ];
        allowedUDPPortRanges = lib.mkForce [ ];
        interfaces = lib.mkForce { };
        trustedInterfaces = lib.mkForce [
          "lo"
          config.services.tailscale.interfaceName
        ];
        allowPing = lib.mkForce false;
      };
    })
  ];
}
