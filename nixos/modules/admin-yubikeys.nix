# The admin's YubiKeys: the ONE place to add or revoke a YubiKey.
#
# Each YubiKey has two resident FIDO2 SSH keys, both requiring PIN + touch:
#   login - SSH login as `architect`  (application "ssh:")
#   sudo  - sudo only, checked by pam_rssh over a forwarded agent
#           (application "ssh:sudo"). Deliberately NOT a login key, so a
#           forwarded agent holding it cannot log in to other hosts.
#
# Revoking a lost YubiKey: delete its entry, commit, push, then upgrade every
# host (nixos/README.md, "Admin YubiKeys"). sudo has no password fallback.
{ config, lib, ... }:
let
  cfg = config.homelab.admin;
  keyNames = lib.attrNames cfg.yubikeys;
  loginKeys = lib.mapAttrsToList (name: k: "${k.login} ${name}-login") cfg.yubikeys;
  sudoKeys = lib.mapAttrsToList (name: k: "${k.sudo} ${name}-sudo") (
    lib.filterAttrs (_: k: k.sudo != null) cfg.yubikeys
  );
  keyBody = k: builtins.elemAt (lib.splitString " " k) 1;
  isHardwareKey = k: lib.hasPrefix "sk-ssh-ed25519@openssh.com " k;
in
{
  options.homelab.admin = {
    user = lib.mkOption {
      type = lib.types.str;
      default = "architect";
      description = "Admin account that gets the YubiKey login and sudo keys.";
    };

    yubikeys = lib.mkOption {
      description = "The admin's YubiKeys, by name. Remove an entry to revoke that YubiKey everywhere.";
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            login = lib.mkOption {
              type = lib.types.str;
              description = "SSH login public key (type and base64 only, no comment).";
            };
            sudo = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "sudo-only public key (type and base64 only, no comment).";
            };
          };
        }
      );
      default = {
        # yubikey_sk_00 / yubikey_sudo_00 on the workstation
        yubikey-00 = {
          login = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIKn9JcmQKEx2sVH7H4shJsrbQocxDF99Xn7P4fFJrDy3AAAABHNzaDo=";
          sudo = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAILlfi+Z3ZjzApxPVcsJypUkjTU2a1vpql2V3x/fHII0+AAAACHNzaDpzdWRv";
        };
        # yubikey_sk_01 / yubikey_sudo_01
        yubikey-01 = {
          login = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAINZIgKM2XHJR/Y5CgvESvOIt4ba3MyjPIM1pFLSi8ef1AAAABHNzaDo=";
          sudo = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIMqpYlZMYZaPfpJqjrXWjodltCe3fgdsxiFEwiaxRy66AAAACHNzaDpzdWRv";
        };
        # yubikey_sk_02 / yubikey_sudo_02
        yubikey-02 = {
          login = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIPiTbygSgSoJF0o8MApZQ4p/n3SuJQ5H3WwRDy3mlkLPAAAABHNzaDo=";
          sudo = "sk-ssh-ed25519@openssh.com AAAAGnNrLXNzaC1lZDI1NTE5QG9wZW5zc2guY29tAAAAIMWLSoF1FV66Z5DBNAvoxEOMvf0+nVzGgcftqKAQEfGxAAAACHNzaDpzdWRv";
        };
      };
    };

    requireHardwareKeys = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Reject any key that is not a FIDO2 (sk-ssh-ed25519) key. Only tests turn this off.";
    };
  };

  config = {
    users.users.${cfg.user}.openssh.authorizedKeys.keys = loginKeys;

    # Root-owned and generated from this file, so a process running as the
    # admin cannot add its own key to bypass the YubiKey.
    environment.etc."ssh/sudo_keys.d/${cfg.user}" = {
      text = lib.concatMapStrings (k: k + "\n") sudoKeys;
      mode = "0444";
    };

    # sudo = signature from a sudo key in the forwarded ssh-agent
    # (YubiKey PIN + touch). No password fallback, and no cached sudo: every
    # sudo asks the YubiKey again.
    security.pam.rssh = {
      enable = true;
      settings = {
        auth_key_file = "/etc/ssh/sudo_keys.d/$ruser";
        cue = true;
      };
    };
    security.pam.services.sudo = {
      rssh = true;
      unixAuth = false;
    };
    security.sudo.execWheelOnly = true;
    security.sudo.extraConfig = ''
      Defaults timestamp_timeout=0
    '';

    assertions = [
      {
        assertion = keyNames != [ ];
        message = "homelab.admin.yubikeys is empty: nobody could log in or sudo.";
      }
      {
        assertion = sudoKeys != [ ];
        message = ''
          No YubiKey has a sudo key, and sudo has no password fallback, so nobody could sudo.
          Generate one per YubiKey and paste the public keys into nixos/modules/admin-yubikeys.nix:
            ssh-keygen -t ed25519-sk -O resident -O verify-required -O application=ssh:sudo -C yubikey_sudo_00 -f ~/.ssh/yubikey_sudo_00
          (nixos/README.md, "Admin YubiKeys")'';
      }
      {
        assertion = !cfg.requireHardwareKeys || lib.all isHardwareKey (loginKeys ++ sudoKeys);
        message = "homelab.admin.yubikeys: every key must be a YubiKey (sk-ssh-ed25519@openssh.com) key.";
      }
      {
        assertion =
          let
            logins = lib.mapAttrsToList (_: k: keyBody "${k.login} x") cfg.yubikeys;
          in
          lib.all (k: !(lib.elem (keyBody k) logins)) sudoKeys;
        message = "homelab.admin.yubikeys: a sudo key must not also be a login key (generate it with -O application=ssh:sudo).";
      }
    ];
  };
}
