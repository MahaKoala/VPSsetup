{ config, lib, pkgs, ... }:
let
  cfg = config.custom.vps.tuiTools;
in
{
  config = {
    # Counters stay empty unless vnstatd is running. The service module's
    # own default is off; follow the TUI toggle unless a host overrides it.
    services.vnstat.enable = lib.mkDefault cfg.enable;

    environment.systemPackages = lib.mkIf cfg.enable (with pkgs; [
      bmon
      iftop
      vnstat
      bottom
      gping
      lsd
    ]);
  };
}
