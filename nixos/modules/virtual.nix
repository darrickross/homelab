# Baseline for every host in nixos/hosts/virtual/ (Proxmox/QEMU guests).
{ modulesPath, ... }:
{
  imports = [ (modulesPath + "/profiles/qemu-guest.nix") ];

  # Lets Proxmox see the guest's IP address and shut it down cleanly.
  services.qemuGuest.enable = true;
}
