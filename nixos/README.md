# NixOS Hosts (Flake)

NixOS machines in the homelab, defined by the [`flake.nix`](../flake.nix) at the root of this repo. Each host pulls its configuration from GitHub and applies it automatically.

## 0 - Relative Folder Structure

- [*root directory*](../README.md)
  - [flake.nix](../flake.nix)
    - Flake entry point. Turns every directory in `nixos/hosts/physical/` and `nixos/hosts/virtual/` into a `nixosConfigurations` output.
  - [flake.lock](../flake.lock)
    - Pinned versions of `nixpkgs`, `sops-nix`, and `nixos-hardware`. Every host builds from exactly these revisions.
  - [.sops.yaml](../.sops.yaml)
    - sops recipients (post-quantum public keys only) and which files each key can decrypt.
  - [/nixos](./README.md) <------------ ***YOU ARE HERE***
    - [/checks](./checks/README.md)
      - Checks run by `nix flake check`, such as the post-quantum recipient check.
    - [/hosts](./hosts/README.md)
      - One directory per machine, in `physical/` or `virtual/`.
    - [/modules](./modules/README.md)
      - Configuration shared by every host, and the physical/virtual baselines.

## 1 - Table of Contents

- [0 - Relative Folder Structure](#0---relative-folder-structure)
- [1 - Table of Contents](#1---table-of-contents)
- [2 - How It Works](#2---how-it-works)
- [3 - Host Naming](#3---host-naming)
  - [3.1 - Adding a New Host](#31---adding-a-new-host)
- [4 - Day-to-Day Changes](#4---day-to-day-changes)
  - [4.1 - Changing a Host](#41---changing-a-host)
  - [4.2 - Updating nixpkgs](#42---updating-nixpkgs)
  - [4.3 - Rolling Back](#43---rolling-back)
- [5 - Secrets](#5---secrets)
  - [5.1 - Post-Quantum Recipients Only](#51---post-quantum-recipients-only)
  - [5.2 - How the Keys Fit Together](#52---how-the-keys-fit-together)
  - [5.3 - One-Time Admin Key Setup](#53---one-time-admin-key-setup)
  - [5.4 - Adding Secrets to a Host](#54---adding-secrets-to-a-host)
  - [5.5 - Rotation](#55---rotation)

## 2 - How It Works

- `flake.nix` reads the directories in `nixos/hosts/physical/` and `nixos/hosts/virtual/`. A directory named `foo` becomes `nixosConfigurations.foo`, and `networking.hostName` defaults to `foo`.
- Every host imports [`modules/common.nix`](./modules/common.nix). It enables flakes, weekly garbage collection, the `architect` admin user with key-only SSH, sops-nix limited to the post-quantum host key, and `system.autoUpgrade`.
- Each host also gets the baseline for its kind: [`modules/physical.nix`](./modules/physical.nix) (systemd-boot, firmware, fwupd, smartd) or [`modules/virtual.nix`](./modules/virtual.nix) (QEMU guest profile and agent).
- `system.autoUpgrade` runs every night around 04:00 (with up to 45 minutes of random delay) and does:

  ```bash
  nixos-rebuild switch --flake github:darrickross/homelab/main#<hostname> --refresh
  ```

  The host only ever deploys what has been **pushed to `main`**. It never updates `flake.lock` itself.

> [!WARNING]
> Anyone who can push to `main` controls every host that tracks it. Keep two-factor authentication and branch protection enabled on this repo. The planned fix, verifying signed commits on the host with comin, is in [`AGENTS.md`](../AGENTS.md#planned-work-nixos-hosts).

> [!NOTE]
> Flakes only see files that git tracks. A new file that has not been `git add`-ed is invisible to `nix build`/`nixos-rebuild`, even in a local checkout. That also means gitignored files such as the `secrets.nix` pattern in [`game-server-satisfactory/nix-configs`](../game-server-satisfactory/nix-configs/README.md) **do not work** with this flake. Use [sops-nix](#5---secrets) instead.

## 3 - Host Naming

| Kind     | Directory                      | Name format     | Named after  | Examples                        |
| -------- | ------------------------------ | --------------- | ------------ | ------------------------------- |
| Physical | `nixos/hosts/physical/<name>/` | `<hw><nn>`      | The hardware | `fwd00` (Framework Desktop #00) |
| Virtual  | `nixos/hosts/virtual/<name>/`  | `<role><nn>-vm` | The role     | `satisfactory01-vm`             |

- A physical machine's identity is the box itself: its hardware config, firmware, and the sops key on its disk. Roles it runs are modules it imports.
- A VM's identity is its role, and it can move between hypervisors.
- Names are lowercase letters, digits, and hyphens, so they are valid DNS labels. The `-vm` suffix is reserved for virtual hosts, and the flake fails to evaluate a host whose name doesn't match its folder.

### 3.1 - Adding a New Host

1. Create `nixos/hosts/<kind>/<name>/default.nix`. It needs at least the hardware config import and `system.stateVersion`.
2. Bring the machine up as in the worked example, [`hosts/physical/fwd00/README.md`](./hosts/physical/fwd00/README.md):
   - install NixOS by hand
   - generate the post-quantum host age key on the machine
   - copy `hardware-configuration.nix` and the public key out
   - push
   - run one manual `nixos-rebuild switch --flake github:...#<name>`

   From then on the host updates itself.

## 4 - Day-to-Day Changes

### 4.1 - Changing a Host

Edit the files, run `nix fmt`, commit, and push. The host applies the change at its next upgrade run. To apply it immediately, run on the host:

```bash
sudo systemctl start nixos-upgrade.service
```

### 4.2 - Updating nixpkgs

Hosts never update `flake.lock` themselves. To take new package versions and security fixes:

```bash
nix flake update
git add flake.lock && git commit -m "Update flake.lock" && git push
```

To move to a new NixOS release, change the `nixpkgs.url` branch in `flake.nix` (for example `nixos-26.11` → `nixos-27.05`), then run `nix flake update`.

### 4.3 - Rolling Back

If an upgrade breaks a host, pick an older generation from the boot menu, or run:

```bash
sudo nixos-rebuild switch --rollback
```

Then fix or revert the commit on `main`. Otherwise the next upgrade run will apply the broken change again.

## 5 - Secrets

Secrets are committed **encrypted** with [sops](https://github.com/getsops/sops) and decrypted on each host at activation by [sops-nix](https://github.com/Mic92/sops-nix). Never write a secret as a literal in a `.nix` file. Anything in a Nix expression is copied into `/nix/store`, which every user on the host can read.

### 5.1 - Post-Quantum Recipients Only

This repo is public, so the encrypted files and their full git history are public forever. Someone can record the ciphertext today and decrypt it later, if a quantum computer ever breaks X25519 or P-256. To guard against that, **every sops recipient must be a post-quantum age key** (`age1pq1...`, from `age-keygen -pq`, age >= 1.3). These keys use a hybrid of ML-KEM-768 and X25519, so they are at least as strong as classical age.

The rule is enforced in three places:

| Where                                               | What it does                                                                                                             |
| --------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| [`.sops.yaml`](../.sops.yaml)                       | Lists only `age1pq1` recipients                                                                                          |
| [`modules/common.nix`](./modules/common.nix)        | Hosts decrypt only with `/var/lib/sops-nix/key.txt`. SSH-derived keys, sops-nix key generation, and GnuPG are turned off |
| [`checks/sops-post-quantum.sh`](./checks/README.md) | `nix flake check` fails if `.sops.yaml` or any encrypted file has a recipient that is not `age1pq1`                      |

> [!NOTE]
> These classical pieces are allowed, because none of them leave anything in the public repo for an attacker to decrypt later:
>
> - The SSH transport.
> - The YubiKey's P-256 wrapping of the admin key, which stays on the workstation (see [5.3](#53---one-time-admin-key-setup)).
> - The TLS connection to GitHub.

### 5.2 - How the Keys Fit Together

| Key               | Private key lives at                                                                    | Recipient of                                      |
| ----------------- | --------------------------------------------------------------------------------------- | ------------------------------------------------- |
| `admin`           | `~/.config/age/homelab-admin-pq.key.age` on the workstation, encrypted to the YubiKey   | Every secrets file                                |
| `host_<hostname>` | `/var/lib/sops-nix/key.txt` on that host (root, 0400). Generated there and never copied | Only `nixos/hosts/<kind>/<hostname>/secrets.yaml` |

The YubiKey's own age identity (`age1yubikey1...`, P-256) is **not** a sops recipient. Its only job is to unlock the post-quantum admin key. Running `nix develop` sets `SOPS_AGE_KEY_CMD` so that each `sops` command unwraps the admin key in memory (one YubiKey touch). The dev shell also unsets the dotfiles' `SOPS_AGE_KEY_FILE`, so the classical identity is never offered.

### 5.3 - One-Time Admin Key Setup

Run this once on the workstation. The admin key is generated and piped straight into encryption, so it never touches the disk in plaintext:

```bash
nix develop
mkdir -p ~/.config/age
YUBIKEY_RECIPIENT=$(age-plugin-yubikey --identity --slot 1 | grep -oE 'age1yubikey1[a-z0-9]+' | head -1)
age-keygen -pq 2>/dev/null \
  | age -e -r "$YUBIKEY_RECIPIENT" -o "$HOMELAB_SOPS_ADMIN_KEY"
```

Get the admin recipient (one YubiKey touch) and paste it into `.sops.yaml` as `&admin`:

```bash
age -d -i "$HOMELAB_SOPS_YUBIKEY_IDENTITY" "$HOMELAB_SOPS_ADMIN_KEY" | age-keygen -y
```

> [!WARNING]
> If the YubiKey is lost, the admin key is lost with it. Hosts still decrypt their own secrets, but nobody can edit them. Before relying on this, add a second recipient for a backup YubiKey (`-r` twice in the command above), or keep a recovery copy of the plaintext key in the Bitwarden vault.

### 5.4 - Adding Secrets to a Host

1. **Generate the host key on the host**, before the first switch that uses secrets:

   ```bash
   sudo install -d -m 0700 /var/lib/sops-nix
   sudo nix-shell -p age --run 'age-keygen -pq -o /var/lib/sops-nix/key.txt'
   sudo nix-shell -p age --run 'age-keygen -y /var/lib/sops-nix/key.txt' | sha256sum   # on the console: note the hash
   ```

2. **Fetch the recipient from the workstation** and check that its hash matches the one from the console:

   ```bash
   ssh <host> "sudo nix-shell -p age --run 'age-keygen -y /var/lib/sops-nix/key.txt'" | tee /dev/stderr | sha256sum
   ```

3. **Add it to `.sops.yaml`** as `&host_<hostname>`, with a creation rule for `nixos/hosts/<kind>/<hostname>/secrets.yaml` that lists `*admin` and `*host_<hostname>`.

4. **Create the secrets file and reference it** from the host:

   ```bash
   nix develop
   sops nixos/hosts/<kind>/<hostname>/secrets.yaml
   ```

   ```nix
   { config, ... }:
   {
     sops.defaultSopsFile = ./secrets.yaml;
     sops.secrets.admin-password-hash.neededForUsers = true;
     users.users.admin.hashedPasswordFile = config.sops.secrets.admin-password-hash.path;
   }
   ```

   NixOS options that take a secret usually have a `*File` variant (`hashedPasswordFile`, `environmentFile`, `privateKeyFile`, ...). Point it at `config.sops.secrets.<name>.path`, which is under `/run/secrets` (RAM-backed, never on disk).

5. **Run `nix flake check`**, then commit and push.

> [!NOTE]
> sops-nix supplies secrets as files at **activation** time. It cannot supply values that Nix needs at **evaluation** time, such as IP addresses in `networking.*`. Plain LAN configuration like that is not a secret: commit it in the host's `default.nix`.

### 5.5 - Rotation

| What                | When                                        | How                                                                                                                                                                                                                                                                                                     |
| ------------------- | ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| A secret's value    | Its own schedule, or after any key exposure | `sops nixos/hosts/<kind>/<hostname>/secrets.yaml`, edit, commit, push                                                                                                                                                                                                                                   |
| Host key            | Reinstall, or suspected compromise          | Generate a new key ([5.4](#54---adding-secrets-to-a-host) steps 1-3), replace it in `.sops.yaml`, then run `sops updatekeys nixos/hosts/<kind>/<hostname>/secrets.yaml`. If the old key was exposed, **also change the secret values**: the old key can still decrypt every past version in git history |
| Admin key / YubiKey | YubiKey lost or replaced                    | Generate a new admin key ([5.3](#53---one-time-admin-key-setup)), replace `&admin` in `.sops.yaml`, then run `sops updatekeys` on every secrets file (decrypt with the old key or the backup)                                                                                                           |
