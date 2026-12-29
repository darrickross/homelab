# Flake Checks

Checks that `nix flake check` runs. Each one is wired into `checks.<system>` in the root [`flake.nix`](../../flake.nix).

## 0 - Relative Folder Structure

- [*root directory*](../../README.md)
  - [/nixos](../README.md)
    - [/checks](./README.md) <------------ ***YOU ARE HERE***
      - [sops-post-quantum.sh](./sops-post-quantum.sh)
        - Fails unless every sops recipient in [`.sops.yaml`](../../.sops.yaml) and in every encrypted file is a post-quantum age key (`age1pq1...`). Also rejects PGP, cloud KMS, and Vault key sources. See [Secrets](../README.md#5---secrets).
    - [/hosts](../hosts/README.md)
    - [/modules](../modules/README.md)

## 1 - Running the Checks

```bash
nix flake check                              # everything, in a sandbox
bash nixos/checks/sops-post-quantum.sh       # just the sops check, from the repo root (needs yq-go)
```

Example of a failing run:

```text
FAIL: .sops.yaml creation_rules[0] (a\.yaml$): recipient is not post-quantum: age1axk0pjjkljflty0yqfkf...
FAIL: .sops.yaml creation_rules[1] (b\.yaml$): uses non-age key source(s): pgp
FAIL: ./nixos/classical.yaml: recipient is not post-quantum: age1axk0pjjkljflty0yqfkf...
sops-post-quantum: 3 problem(s) found
```
