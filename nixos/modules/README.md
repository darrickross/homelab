# Shared NixOS Modules

Configuration shared across hosts in [`../hosts`](../hosts/README.md): `common.nix` for every host, plus a baseline per kind.

## 0 - Relative Folder Structure

- [*root directory*](../../README.md)
  - [/nixos](../README.md)
    - [/checks](../checks/README.md)
    - [/hosts](../hosts/README.md)
    - [/modules](./README.md) <------------ ***YOU ARE HERE***
      - [admin-yubikeys.nix](./admin-yubikeys.nix)
        - **The** list of the admin's YubiKeys (login and sudo keys). Add or revoke a YubiKey here. Wires sudo to `pam_rssh` with no password fallback.
      - [common.nix](./common.nix)
        - Imported by every host: flakes, garbage collection, key-only SSH, nightly `system.autoUpgrade` from GitHub, and sops-nix limited to the post-quantum host key.
      - [physical.nix](./physical.nix)
        - Imported by every host in `hosts/physical/`: systemd-boot, redistributable firmware, fwupd, smartd.
      - [virtual.nix](./virtual.nix)
        - Imported by every host in `hosts/virtual/`: QEMU guest profile and qemu-guest-agent.
