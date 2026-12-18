# Admin account, Nix daemon trust, and deploy-time assertions.
# The assertion pattern is derived from
# https://github.com/dreamsofcode-io/nixos-vps (MIT).
# See ./LICENSES/nixos-vps-MIT.txt.
{ config, lib, ... }:
let
  admin = config.custom.vps.adminUser;
  hash = config.users.users.${admin}.hashedPassword;
  keys = config.users.users.${admin}.openssh.authorizedKeys.keys;
in
{
  imports = [
    ./vps_configuration.nix
    ./modules
    ./services
  ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # Root can deploy. The admin user is also trusted so `just deploy` can
  # copy closures over SSH. A trusted Nix user has root-equivalent power.
  nix.settings.trusted-users = [ "root" admin ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  assertions = [
    {
      assertion = hash != null
        && builtins.match ".*[^[:space:]].*" hash != null
        && !(builtins.elem hash [ "!" "!!" "*" ]);
      message = "Set a non-empty admin password hash in settings.nix (hashedPassword) before deploying.";
    }
    {
      assertion = lib.any
        (key: builtins.match ".*[^[:space:]].*" key != null)
        keys;
      message = "Set at least one non-empty admin SSH public key in settings.nix (sshKeys) before deploying.";
    }
  ];
}
