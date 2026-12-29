# Baseline for every host in nixos/hosts/physical/ (bare-metal machines).
{ lib, ... }:
{
  # UEFI boot with systemd-boot. Override per host if a machine needs GRUB.
  boot.loader.systemd-boot.enable = lib.mkDefault true;
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  # GPU/Wi-Fi/CPU firmware blobs, needed by most real hardware.
  hardware.enableRedistributableFirmware = true;

  # BIOS and device firmware updates from LVFS: `fwupdmgr refresh && fwupdmgr update`.
  services.fwupd.enable = true;

  # Disk health monitoring.
  services.smartd.enable = lib.mkDefault true;
}
