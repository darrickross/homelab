# Settings shared by every host in nixos/hosts/. Anything here can be
# overridden per host; values wrapped in lib.mkDefault can be overridden by
# a plain assignment, anything else needs lib.mkForce.
{ config, lib, ... }:
{
  # The admin's YubiKeys (SSH login and sudo keys): add or revoke them there.
  imports = [ ./admin-yubikeys.nix ];

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      auto-optimise-store = true;
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
  };

  # Pull this flake from GitHub and switch to it on a timer. The host only
  # ever deploys what is committed and pushed to the tracked branch.
  # flake.lock is never updated here: update it in the repo and push.
  system.autoUpgrade = {
    enable = lib.mkDefault true;
    flake = "github:darrickross/homelab/main#${config.networking.hostName}";
    flags = [
      "--refresh" # do not reuse Nix's cached copy of the GitHub tarball
      "-L" # full build logs in the journal
    ];
    dates = lib.mkDefault "04:00";
    randomizedDelaySec = "45min";
    allowReboot = lib.mkDefault false;
  };

  # sops-nix: every recipient must be post-quantum (see nixos/README.md, Secrets).
  # The host decrypts with its own age1pq1 identity, generated on the host with
  # `age-keygen -pq`. Every classical key source sops-nix offers is turned off:
  #   - sshKeyPaths: SSH host keys convert to classical X25519 age keys
  #   - generateKey: sops-nix's generator runs `age-keygen` without -pq
  #   - gnupg: PGP is classical
  sops = {
    age = {
      keyFile = "/var/lib/sops-nix/key.txt";
      sshKeyPaths = [ ];
      generateKey = false;
    };
    gnupg.sshKeyPaths = [ ];
  };

  time.timeZone = lib.mkDefault "America/New_York";
  i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";

  # Admin account on every host. SSH login and sudo both need a YubiKey
  # (PIN + touch); the keys live in admin-yubikeys.nix. The password, set
  # with `passwd`, is only for logging in at the physical console.
  users.users.architect = {
    isNormalUser = true;
    description = "architect";
    extraGroups = [ "wheel" ];
  };

  # Key-only SSH.
  services.openssh = {
    enable = lib.mkDefault true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = lib.mkDefault "no";
    };
  };
}
