# Infrastructure Services

The following is a series of HomeLab services and Game servers which are built for a personal homelab.

Each service is provided as is for anyone to copy and run themselves. As I get services up in my environment I will update this repo with those new services. However I will not be posting any of my core infrastructure like routers, firewalls, hypervisors, or domain controllers. These are too critical to my infrastructure to be posted publicly.

## 0 - Relative Folder Structure

- [*root directory*](README.md) <------------ ***YOU ARE HERE***
  - [/docs](/docs/README.md)
  - [/game-server-satisfactory](./game-server-satisfactory/README.md)
    - Satisfactory Local Game Server - <https://www.satisfactorygame.com/>
  - [/nixos](./nixos/README.md)
    - NixOS hosts built from the root [`flake.nix`](./flake.nix) that track this repo and update themselves.
