# AGENTS.md — Agent guidance for this homelab repo

## What this repo is

A **public** infrastructure-as-code repo for a personal homelab. It contains
Ansible automation for Proxmox hypervisors, NixOS/Ubuntu configs for a
Satisfactory game server, and supporting documentation. Core infrastructure
(routers, firewalls, hypervisor internals beyond what's here, domain
controllers) is deliberately **not** published — do not add configs or details
for those systems.

## Repo layout

| Path                        | Purpose                                                                                    |
| --------------------------- | ------------------------------------------------------------------------------------------ |
| `ansible/site.yml`          | Main playbook — configures the Proxmox hypervisors end to end                              |
| `ansible/inventory/`        | `hosts.yml` (group `hypervisors_proxmox`) plus per-host vars in `host_vars/`               |
| `ansible/collections/`      | In-repo custom collections: `darrickross.proxmox` and `darrickross.debian`                 |
| `game-server-satisfactory/` | Satisfactory dedicated server — `nix-configs/` (preferred) and `simple-ubuntu-configs/`    |
| `docs/`                     | Guides: certificate management (Windows CA), NixOS notes, pihole, full command output logs |
| `flake.nix`, `nixos/`       | NixOS hosts flake: `nixos/hosts/{physical,virtual}/<name>/`, shared `nixos/modules/`       |
| `.sops.yaml`                | sops recipients for the flake (post-quantum public keys only)                              |

Two `ansible.cfg` files exist and both matter: the root one pins the inventory
path (so `ansible-playbook ansible/site.yml` works from the repo root), and
`ansible/ansible.cfg` sets `collections_paths = ./collections:...` so the
in-repo collections resolve. Run ansible commands from the repo root.

## Ansible conventions

- Roles live inside the in-repo collections under
  `ansible/collections/ansible_collections/darrickross/<collection>/roles/`.
  New reusable roles go there (`debian` for generic Debian-family work,
  `proxmox` for Proxmox-specific work), not in a top-level `roles/` dir —
  `ansible/roles/` exists but is vestigial.
- Roles follow the standard shape: `defaults/main.yml` for tunables (prefixed
  with the role name, e.g. `networking_p2p0_mtu`, `nginx_proxy_ssl_certificate`),
  `handlers/`, `meta/`, `tasks/`, `templates/`.
- `site.yml` starts with a **serial SSH warm-up play**. This is load-bearing:
  the SSH key is a YubiKey (`~/.ssh/yubikey_sk`, `ed25519-sk`) that can service
  only one auth request at a time, so multiplexed connections are established
  one host at a time before parallel plays run. Do not remove it or make it
  parallel.
- Service changes should be fail-safe like the `nginx_proxy` role: template
  with `backup: true`, `nginx -t` before reload, `rescue:` restores the backup.
  Recent work also made nginx wait (systemd path unit + `ExecStartPre` loop)
  for the Proxmox-managed cert to exist before starting — preserve that
  ordering when touching either side.
- Lint before committing: `yamllint` (config `.yamllint.yml`, line-length
  disabled) and `ansible-lint` (config `.ansible-lint`, only
  `galaxy[no-changelog]` skipped). VS Code settings in `.vscode/` expect the
  Red Hat Ansible extension.

## NixOS hosts (flake)

Full docs: `nixos/README.md`. The things not to break:

- **Host discovery and naming.** Every directory in `nixos/hosts/physical/`
  or `nixos/hosts/virtual/` becomes `nixosConfigurations.<dir>`, with
  `common.nix` plus `physical.nix` or `virtual.nix` imported. Physical hosts
  are named after the hardware (`<hw><nn>`, e.g. `fwd00`). Virtual hosts are
  named after the role (`<role><nn>-vm`). `flake.nix` asserts the `-vm` rule,
  so don't weaken it.
- **Flakes only see git-tracked files.** `git add` before any `nix` command.
  A gitignored file such as `secrets.nix` is invisible to the flake.
- **sops is post-quantum only.** Every recipient must be `age1pq1...`
  (`age-keygen -pq`, age >= 1.3).
  - `common.nix` turns off sops-nix's `sshKeyPaths`, `generateKey`, and
    GnuPG. Hosts decrypt only with `/var/lib/sops-nix/key.txt`, which is
    generated on the host.
  - `nix flake check` runs `nixos/checks/sops-post-quantum.sh`. Never add
    classical, `age1yubikey1`, SSH-derived, PGP, or KMS recipients.
  - The admin key is a post-quantum key stored encrypted to the YubiKey.
    `nix develop` wires it in through `SOPS_AGE_KEY_CMD`.
- **Admin access is YubiKey-only.** `nixos/modules/admin-yubikeys.nix` is
  the single list of the admin's YubiKeys. Each one has a `login` key
  (`ssh:`) and a separate `sudo` key (`ssh:sudo`), all `sk-ssh-ed25519`
  with PIN + touch.
  - sudo is `pam_rssh` over a forwarded agent, with `unixAuth = false` (no
    password fallback) and `timestamp_timeout=0`.
  - The trusted sudo keys live in the root-owned
    `/etc/ssh/sudo_keys.d/<user>`. Never point `pam_rssh` at a file the user
    can write.
  - Never make a sudo key a login key. The forwarded agent must not be able
    to log in elsewhere.
  - Revoking a YubiKey means deleting its entry and upgrading every host.
  - The assertions in the module guard against lockout. Don't remove them.
- **Evaluation-time values are not secrets.** sops-nix supplies files at
  activation, so LAN config such as IPs is committed in plain text. Real
  secrets go through `*File` options pointing at
  `config.sops.secrets.<name>.path`.
- **Bring-up is manual:** install, generate the host age key, copy out
  `hardware-configuration.nix` and the public key, push, then one
  `nixos-rebuild switch --flake github:darrickross/homelab/main#<name>`. The
  worked example is `nixos/hosts/physical/fwd00/README.md`.
- **Testing.** Validate in a scratch copy of the repo with `git add -A` and
  **no commit**: commits are GPG-signed with the YubiKey and will prompt.
  `nix flake check`, `nix build ...toplevel --dry-run`, and
  `pkgs.testers.runNixOSTest` (KVM works in WSL here) all run fine there.

### Planned work (NixOS hosts)

Agreed direction, not built yet. Pick this up before extending deployment:

1. **Replace `system.autoUpgrade` with comin.** Today a host deploys
   whatever is on `main`, so a compromised GitHub account means root on
   every host, and GitHub's "Verified" badge accepts any key uploaded to
   the account. comin's `services.comin.gpgPublicKeyPaths` (or
   `sshAllowedSignersPath`) deploys only commits signed by a key pinned in
   the host config. It also has `machineId` binding, Prometheus metrics,
   and `testing-<hostname>` branches.
2. **Harden the admin key wrapping.** The YubiKey wraps the post-quantum
   admin key with P-256, which is classical. A stolen copy of that file
   (from a backup or an old disk) could be unwrapped in a post-quantum
   future without the YubiKey.
   - Plan: put a passphrase layer (age scrypt) inside the YubiKey wrapping.
     Test that it unwraps through `SOPS_AGE_KEY_CMD`.
   - Evaluate `age-plugin-fido2-hmac` (it depends on working through the
     Windows-side YubiKey wrapper).
   - Keep the recovery copy in a *personal* Bitwarden vault item, not an
     organization collection, whose keys are RSA-wrapped.
3. **VMs behave like containers.**
   - The system disk is disposable and built from the flake.
   - A separate **identity disk** holds the sops key, SSH host keys, and
     `machine-id`. It is excluded from backups; if lost, re-enroll.
   - A separate **data disk** holds service state and is backed up.
   - The base image comes from `nixos-rebuild build-image` (qcow2,
     `.#vm-bootstrap`) and is never booted before cloning, so no Proxmox
     template.
   - A `vm-bootstrap` config runs an idempotent `identity-init` service that
     runs `age-keygen -pq` if no key exists.
4. **VM lifecycle states to support:**
   - fresh enrollment
   - redeploy while running (comin)
   - restart after shutdown
   - system disk replaced by a host-specific image
   - enrollment stalled
   - restore from backup
   - identity lost
   - migration between hypervisors
   - scale-out
   - key compromise
   - decommission (also purge backups that hold keys)

   Snapshot the data disk before service-version upgrades.
5. **Enrollment as an Ansible playbook with tagged phases.**
   - `provision`: Terraform creates the VM, and the recipient is read
     through the Proxmox guest-agent file-read API, not SSH.
   - `register`: a PR adds the public key to `.sops.yaml`.
   - `approve`: human only, with the YubiKey. `sops updatekeys`, then a
     signed merge.
   - `deploy`: the host follows its config.

   A runner must never hold a key that can decrypt existing secrets. It may
   *create* new sops files from generated values, which needs only public
   keys.
6. **Minimal SSH.**
   - Terraform imports the flake-built image.
   - The host name is passed in through SMBIOS, so the bootstrap config
     knows which `#<name>` to follow.
   - The guest agent is limited to read-only RPCs (`--allow-rpcs`).
   - Disks are formatted by `autoFormat` or systemd-repart.
   - comin handles deploys and reports status through metrics.
   - SSH stays as human break-glass access with the YubiKey.
   - Avoid the nixos-anywhere Terraform module as the main path, since it
     deploys over SSH.
7. **Signed tags gate dangerous automation.** A future runner acts only on
   `deploy/<host>/...` tags signed by the owner's key. It checks them with
   `git verify-tag` against an allowed-signers list kept in its own
   config, not read from the repo. Prefer a pull-based agent in the lab
   over a self-hosted GitHub runner: on a public repo, fork PRs can run code
   on a self-hosted runner. Runner credentials (Proxmox token, SSH key) are
   deliberate exceptions to the YubiKey-only rule, and are issued from BWS
   through their own machine account.
8. **Terraform scope.** VM definitions can live here. Cluster-level
   hypervisor config probably cannot, per "What this repo is". Terraform
   state is plaintext, so no private keys or secrets may pass through it.

## Credentials and secrets

This repo is public and contains **no secrets** — keep it that way. The
secrets machinery lives in the sibling `dotfiles` repo (see
`../dotfiles/AGENTS.md`), which manages this machine via Nix Home Manager:

- Application secrets live in **Bitwarden Secrets Manager (BWS)**, never on
  disk and never in this repo. Anything that needs a secret is run as
  `cbws-exec -- <command>` (e.g. `cbws-exec -- ansible-playbook site.yml`),
  which injects each secret as an env var named after its BWS **Key**
  (`SCREAMING_SNAKE_CASE`) for that process tree only. List what's available
  with `cbws-list-available-secrets`; write with `cbws-secret-set <KEY>`
  (value via stdin). Full guide: `~/.local/share/doc/cbws/secrets.md`
  (source: `../dotfiles/docs/secrets.md`). Every command supports `--help`.
- Never export `BWS_ACCESS_TOKEN` into a shell — the former
  `bws-load-local-machine-credential` command was removed on purpose; the
  token only ever exists inside a `cbws-exec` process tree. Direct `bws`
  calls are not part of the workflow.
- If a playbook or script here needs a secret, read it from an environment
  variable and document that it's injected via
  `cbws-exec -- ansible-playbook …`. Never hardcode secret values, write
  them to tracked files, `/tmp`, or shell rc files, and never echo them
  into logs/output.
- SSH and GPG are YubiKey-backed through Windows-side wrappers (this is WSL2;
  the key is not passed through via USB). Expect touch/PIN prompts during
  ansible runs; don't "fix" auth by generating soft keys.
- The game-server pattern for host-local secrets: `example-secrets.nix` is the
  committed template; the real `secrets.nix` is created on the target host and
  is gitignored (`nix-configs/.gitignore`). Follow the same
  template-plus-gitignore pattern for anything new that holds real IPs/values
  you don't want published.
- `.gitignore` already excludes Terraform state/`*.tfvars`, `.env*`, and
  Packer artifacts in anticipation of future IaC — keep those out of git.

## Tooling on this machine

Packages and CLIs (ansible, bws, sops, etc.) are managed declaratively by Home
Manager in the `dotfiles` repo. Do not `pip install`, `apt install`, or
`nix-env -i` tooling here — add it to the appropriate module in
`../dotfiles/.config/home-manager/` and run `hms`. (The `pip install ansible`
step in `ansible/README.md` is generic advice for other users of this public
repo, not for this machine.)

## Documentation conventions

- Every directory has a `README.md` that begins with a
  "0 - Relative Folder Structure" section linking parent/children with a
  `<------------ ***YOU ARE HERE***` marker, and longer docs use numbered
  headings with a Table of Contents. Match this when adding or moving docs,
  and update the affected folder-structure lists (including the root
  `README.md`).
- LF line endings only.
- Markdown tables written for humans should have aligned pipe columns
  (`../dotfiles/scripts/markdown/fix-tables.py` automates this).
- Docs favor full worked examples — exact commands, expected output blocks,
  and GitHub-style `> [!NOTE]`/`> [!WARNING]` admonitions. Long raw logs go in
  `docs/full-output-examples/`.
