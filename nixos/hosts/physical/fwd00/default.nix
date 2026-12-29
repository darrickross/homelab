# fwd00: Framework Desktop (AMD Ryzen AI Max 300 series), bare metal.
# Bring-up steps: ./README.md
{ inputs, lib, ... }:
let
  # Generated on this machine by the NixOS installer and copied here
  # (README step 3.4). Until it exists the build fails with the message below.
  hardwareConfig = ./hardware-configuration.nix;
  haveHardwareConfig = builtins.pathExists hardwareConfig;
in
{
  imports = [
    inputs.nixos-hardware.nixosModules.framework-desktop-amd-ai-max-300-series
  ]
  ++ lib.optional haveHardwareConfig hardwareConfig;

  assertions = [
    {
      assertion = haveHardwareConfig;
      message = "fwd00: nixos/hosts/physical/fwd00/hardware-configuration.nix is missing. Copy /etc/nixos/hardware-configuration.nix from the machine (nixos/hosts/physical/fwd00/README.md, step 3.4).";
    }
  ];

  # Framework Desktop is always x86_64. hardware-configuration.nix sets this
  # too; setting it here keeps the missing-file assertion above readable.
  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

  # The NixOS release this machine was first installed with. Set it to match
  # the installer ISO and never change it afterwards.
  system.stateVersion = "26.11";
}
