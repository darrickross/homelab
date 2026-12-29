# Settings shared by every host in nixos/hosts/. Anything here can be
# overridden per host; values wrapped in lib.mkDefault can be overridden by
# a plain assignment, anything else needs lib.mkForce.
{ config, lib, ... }:
{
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

  # Admin account on every host. Login is SSH with a YubiKey only. sudo asks
  # for the account password, which is set with `passwd` (by the installer or
  # by hand) and kept across rebuilds because users stay mutable.
  users.users.architect = {
    isNormalUser = true;
    description = "architect";
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIKn9JcmQKEx2sVH7H4shJsrbQocxDF99Xn7P4fFJrDy3AAAABHNzaDo= yubikey_sk_00"
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAINZIgKM2XHJR/Y5CgvESvOIt4ba3MyjPIM1pFLSi8ef1AAAABHNzaDo= yubikey_sk_01"
      "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIPiTbygSgSoJF0o8MApZQ4p/n3SuJQ5H3WwRDy3mlkLPAAAABHNzaDo= yubikey_sk_02"
    ];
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
