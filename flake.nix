{
  description = "NixOS hosts for the homelab";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    # Encrypted secrets, decrypted on the host at activation time.
    # See nixos/README.md section "Secrets".
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hardware profiles for physical machines (e.g. Framework Desktop).
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      sops-nix,
      ...
    }:
    let
      inherit (nixpkgs) lib;

      # Every directory in nixos/hosts/physical/ and nixos/hosts/virtual/ is a
      # host. The directory name is the host name and the nixosConfigurations
      # attribute name: nixos/hosts/physical/fwd00/ builds with
      # `nixos-rebuild switch --flake .#fwd00`.
      #
      # Naming rule (nixos/README.md, "Host Naming"), enforced here:
      #   physical: <hw><nn>       e.g. fwd00  (must NOT end in -vm)
      #   virtual:  <role><nn>-vm  e.g. satisfactory01-vm
      kinds = {
        physical = {
          module = ./nixos/modules/physical.nix;
          nameOk = name: !(lib.hasSuffix "-vm" name);
          rule = "physical host names must not end in -vm";
        };
        virtual = {
          module = ./nixos/modules/virtual.nix;
          nameOk = name: lib.hasSuffix "-vm" name;
          rule = "virtual host names must end in -vm";
        };
      };

      hostsOfKind =
        kind:
        let
          dir = ./nixos/hosts + "/${kind}";
        in
        lib.optionals (builtins.pathExists dir) (
          builtins.attrNames (lib.filterAttrs (_: type: type == "directory") (builtins.readDir dir))
        );

      mkHost =
        kind: name:
        assert lib.assertMsg (kinds.${kind}.nameOk
          name
        ) "nixos/hosts/${kind}/${name}: ${kinds.${kind}.rule}";
        lib.nixosSystem {
          specialArgs = { inherit self inputs; };
          modules = [
            sops-nix.nixosModules.sops
            ./nixos/modules/common.nix
            kinds.${kind}.module
            (./nixos/hosts + "/${kind}/${name}")
            { networking.hostName = lib.mkDefault name; }
          ];
        };

      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      nixosConfigurations = lib.concatMapAttrs (
        kind: _: lib.genAttrs (hostsOfKind kind) (mkHost kind)
      ) kinds;

      # `nix fmt` formats every .nix file in the repo.
      formatter = lib.genAttrs systems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);

      # `nix flake check` fails if any sops recipient is not post-quantum.
      checks = lib.genAttrs systems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          sops-post-quantum =
            pkgs.runCommand "sops-post-quantum"
              {
                nativeBuildInputs = [
                  pkgs.yq-go
                  pkgs.findutils
                ];
              }
              ''
                cd ${self}
                bash ${./nixos/checks/sops-post-quantum.sh}
                touch $out
              '';
        }
      );

      # `nix develop`: tools for editing secrets. sops decrypts with the
      # post-quantum admin key, which is stored encrypted to the YubiKey and
      # unwrapped on demand (one YubiKey touch per sops command).
      # age-plugin-yubikey comes from the user's PATH (Home Manager), not here.
      devShells = lib.genAttrs systems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShellNoCC {
            packages = [
              pkgs.age # >= 1.3 for `age-keygen -pq`
              pkgs.sops
              pkgs.yq-go
            ];
            shellHook = ''
              export HOMELAB_SOPS_YUBIKEY_IDENTITY="''${HOMELAB_SOPS_YUBIKEY_IDENTITY:-''${SOPS_AGE_KEY_FILE:-$HOME/.config/age/yubikey-identity.txt}}"
              export HOMELAB_SOPS_ADMIN_KEY="''${HOMELAB_SOPS_ADMIN_KEY:-$HOME/.config/age/homelab-admin-pq.key.age}"
              export SOPS_AGE_KEY_CMD="${pkgs.age}/bin/age -d -i $HOMELAB_SOPS_YUBIKEY_IDENTITY $HOMELAB_SOPS_ADMIN_KEY"
              # Only the post-quantum admin key may decrypt here; drop the
              # classical YubiKey identity that the dotfiles export.
              unset SOPS_AGE_KEY_FILE
            '';
          };
        }
      );
    };
}
