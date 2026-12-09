# nixos-conf

Declarative NixOS + Home Manager flake configuration for two `x86_64-linux` hosts:

- **`lapnix`** ([hosts/laptop/laptop.nix](hosts/laptop/laptop.nix)) — ASUS laptop (AMD, legacy LUKS/ext4, `wpa_supplicant` Wi-Fi, `asusd`, Steam, NetBird)
- **`desknix`** ([hosts/desktop/desktop.nix](hosts/desktop/desktop.nix)) — Desktop workstation (AMD + NVIDIA, Disko LUKS2/Btrfs, `iwd` Wi-Fi, Docker, libvirt/KVM, Steam, FAF, BAR Native, Deadband, local CUDA ASR/TTS, LM Studio, NetBird)

Common system settings live in [base.nix](base.nix), user environment & dotfiles in [home.nix](home.nix) and `dotfiles/`, and SOPS secrets in [sops.nix](sops.nix).

## Documentation

- [Module documentation](modules.md)
- [Installing NixOS with Disko](install.md)
- [List of external inputs](external.md)
- [Antigravity (`agy`) configuration](dotfiles/gemini/README.md)
- [Neovim keybinds & LSP notes](dotfiles/nvim/README.md)

## Common commands

```bash
nh os switch          # rebuild and switch the current host (uses NH_OS_FLAKE=~/nixos-conf)
nh os test            # build and activate without adding a boot entry
nix flake check       # evaluate hosts and run flake checks (e.g. BAR adapter unit tests)
nix fmt               # format Nix and Python files via treefmt
```

## Formatting and Git hooks

Home Manager installs the formatters (`nixfmt`, `ruff`), `treefmt`, and `betterleaks`, and configures Git hooks for `~/nixos-conf`. On commit, the pre-commit hooks run `treefmt --fail-on-change --no-cache` (formatting modified Nix and Python files in the working tree), `ruff check` on Python files, and `betterleaks` on staged changes. If formatting changes files, review and stage the changes before retrying the commit.

Run `treefmt` or `nix fmt` to format configured files in the working tree. A clone at a different path needs its own hook configuration.

## Setup Sops-nix

`sops.nix` reads the host's decryption key from `/home/finn/.config/sops/age/keys.txt`.

1. Generate a dedicated age key (keep SSH keys separate and passphrase-protected)
```bash
mkdir -p ~/.config/sops/age
chmod 700 ~/.config/sops/age
nix shell nixpkgs#age -c age-keygen -o ~/.config/sops/age/keys.txt
chmod 600 ~/.config/sops/age/keys.txt
```

2. Print the age public key
```bash
nix shell nixpkgs#age -c age-keygen -y ~/.config/sops/age/keys.txt
```

3. Add your public key to `.sops.yaml`
```yaml
keys:
  - &lapnix age1sxluvsegl5a5f7mv2pnh2y9rqym8tdhdgrwwygz0yk2wljjmlpqs9y9cq2
  - &desknix age1c2yjs0zk7uwpqmc7hw8vrd07ev8zweq95wd0hct4te80v4j2cdxqkqhmny
  - &<new name here> <your age public key>
creation_rules:
  # binary files
  - path_regex: secrets/[^/]+\.(bin|key|pem|crt|der|p12|pfx|gpg|asc)$
    input_type: binary
    output_type: binary
    key_groups:
      - age:
          - *lapnix
          - *desknix
          - *<new name here>

  # supported file types
  - path_regex: secrets/[^/]+\.(yaml|json|env|ini|sops)$
    key_groups:
      - age:
          - *lapnix
          - *desknix
          - *<new name here>
```

4. Re-encrypt the secret data keys on a host that already has access (without writing plaintext to disk)
```bash
find ~/nixos-conf/secrets/ -type f -exec sops updatekeys -y {} +
```
