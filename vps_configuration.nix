# Provider-agnostic machine profile for nixos-anywhere.
# The reference repository uses this filename for the disk and boot
# profile of one provider image. This file keeps that role and targets
# KVM VPS products that nixos-anywhere can repartition.
{ config, lib, modulesPath, ... }:
let
  disk = config.custom.vps.diskDevice;
in
{
  imports = [
    "${modulesPath}/profiles/qemu-guest.nix"
  ];

  boot.loader.grub = {
    enable = true;
    device = disk;
    efiSupport = true;
    efiInstallAsRemovable = true;
  };
  boot.loader.timeout = 1;
  boot.kernelParams = [ "console=tty0" "console=ttyS0,115200" ];

  disko.devices.disk.main = {
    type = "disk";
    device = disk;
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
        };
        esp = {
          size = "512M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };

  networking.useDHCP = lib.mkDefault true;
  time.timeZone = lib.mkDefault "UTC";
  i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";

  system.stateVersion = "26.05";
}
