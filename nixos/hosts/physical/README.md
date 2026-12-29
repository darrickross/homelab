# Physical Hosts

Bare-metal machines. Each directory is named after the **hardware**, `<hw><nn>` (it must not end in `-vm`), because the machine's identity is the box itself: its hardware config, firmware, and the sops key on its disk. Every host here also imports [`modules/physical.nix`](../../modules/physical.nix).

## 0 - Relative Folder Structure

- [*root directory*](../../../README.md)
  - [/nixos](../../README.md)
    - [/hosts](../README.md)
      - [/physical](./README.md) <------------ ***YOU ARE HERE***
        - [/fwd00](./fwd00/README.md)
          - Framework Desktop (AMD Ryzen AI Max 300 series).
      - [/virtual](../virtual/README.md)
