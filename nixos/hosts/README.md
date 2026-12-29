# NixOS Host Definitions

One directory per machine, grouped by kind. The directory name is the host name and the flake output name. The flake refuses names that break the naming rule for their kind. See [Host Naming](../README.md#3---host-naming).

## 0 - Relative Folder Structure

- [*root directory*](../../README.md)
  - [/nixos](../README.md)
    - [/checks](../checks/README.md)
    - [/hosts](./README.md) <------------ ***YOU ARE HERE***
      - [/physical](./physical/README.md)
        - Bare-metal machines, named after the hardware: `<hw><nn>`.
      - [/virtual](./virtual/README.md)
        - Proxmox/QEMU guests, named after the role: `<role><nn>-vm`.
    - [/modules](../modules/README.md)
