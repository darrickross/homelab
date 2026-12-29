# Virtual Hosts

Proxmox/QEMU guests. Each directory is named after the **role**, `<role><nn>-vm` (for example `satisfactory01-vm`), because a VM's identity is its function and it can move between hypervisors. Every host here also imports [`modules/virtual.nix`](../../modules/virtual.nix).

No VMs are defined yet.

## 0 - Relative Folder Structure

- [*root directory*](../../../README.md)
  - [/nixos](../../README.md)
    - [/hosts](../README.md)
      - [/physical](../physical/README.md)
      - [/virtual](./README.md) <------------ ***YOU ARE HERE***
