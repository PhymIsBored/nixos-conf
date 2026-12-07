# Installing NixOS with Disko

[< back to readme](readme.md)

This repository uses [disko](https://github.com/nix-community/disko) (`modules/disko-btrfs-luks.nix`) to declaratively partition, encrypt, format, and mount the target disk before installing NixOS.

## Disk layout

`modules/disko-btrfs-luks.nix` creates a single-disk GPT layout:

- **ESP (`2G`, FAT32)** mounted at `/boot`
- **LUKS2 (`cryptroot`, remaining space)** with `allowDiscards` and `bypassWorkqueues`, formatted as **Btrfs** (`compress=zstd`, `noatime`) with subvolumes:
  - `@` -> `/`
  - `@nix` -> `/nix`
  - `@home` -> `/home` (`neededForBoot = true` for `sops-nix`)
  - `@snapshots` -> `/.snapshots`
  - `@home-snapshots` -> `/home/.snapshots`
  - `@steam` -> `/home/finn/.local/share/Steam`

Swap is provided by `zramSwap` in `modules/disko-btrfs-luks.nix` (no disk swap partition).

## 1. Boot the NixOS live ISO

1. Boot the NixOS live ISO in **UEFI mode** (`systemd-boot` requires UEFI).
2. Switch to a root shell for the installation:
   ```bash
   sudo -i
   ```
3. (Optional) Set a German keyboard layout on the console:
   ```bash
   loadkeys de-latin1-nodeadkeys
   ```
4. Connect to the internet (Ethernet works automatically; on the graphical ISO use NetworkManager, or `nmtui` / `wpa_cli` on the minimal ISO).

## 2. Clone the repository and find the target disk

```bash
nix-shell -p git --run "git clone https://github.com/PhymIsBored/nixos-conf.git /tmp/nixos-conf"
cd /tmp/nixos-conf
```

Identify the target disk and its persistent `/dev/disk/by-id/...` path (choose the **whole disk**, not a `-partN` entry):

```bash
lsblk -d -o NAME,SIZE,MODEL
ls -la /dev/disk/by-id/
```

## 3. Configure the target disk

Edit the host file for the machine you are installing:

- Laptop (`lapnix`): `hosts/laptop/laptop.nix`
- Desktop (`desknix`): `hosts/desktop/desktop.nix`

Ensure the host imports `../../modules/disko-btrfs-luks.nix` and sets its disk's `by-id` path:

```nix
imports = [
  # ...
  ../../modules/disko-btrfs-luks.nix
];

disko.devices.disk.main.device = "/dev/disk/by-id/<your-disk-id>";
```

If migrating a host from an older non-disko install (such as `lapnix`), also remove the legacy `fileSystems`, `boot.initrd.luks.devices`, and `swapDevices` entries from `hosts/<host>/hardware-configuration.nix` so they don't conflict with disko.

*(If installing on different hardware than the existing desktop or laptop, also inspect `nixos-generate-config --no-filesystems --show-hardware-config` and update kernel modules / CPU microcode in `hosts/<host>/hardware-configuration.nix`.)*

## 4. Partition, encrypt, format, and mount with disko

> **Warning:** This erases **all existing data** on the configured disk.

Replace `<host>` with `lapnix` or `desknix`:

```bash
nix --experimental-features "nix-command flakes" run github:nix-community/disko/latest -- \
  --mode destroy,format,mount \
  --flake .#<host>
```

Disko will prompt interactively for the LUKS2 passphrase for `cryptroot`.

Verify that the partitions and Btrfs subvolumes are mounted under `/mnt`:

```bash
lsblk -f
mount | grep /mnt
```

## 5. Install NixOS

```bash
nixos-install --root /mnt --flake .#<host> --option accept-flake-config true
```

`--option accept-flake-config true` trusts the `nixConfig` in `flake.nix` so `nixos-install` uses the `cache.nixos-cuda.org` binary cache (required for `desknix` CUDA packages) instead of building them from source. Without that flag, Nix will prompt you interactively to allow the setting.

When prompted at the end, set the `root` password.

## 6. Post-install setup (before rebooting)

1. **Set the `finn` user password** (required to log in via SDDM, since `base.nix` does not set an initial password):
   ```bash
   nixos-enter --root /mnt -c 'passwd finn'
   ```

2. **Copy this repo to `/home/finn/nixos-conf`** (keeps your updated disk ID and matches `programs.nh.flake`):
   ```bash
   cp -a /tmp/nixos-conf /mnt/home/finn/nixos-conf
   nixos-enter --root /mnt -c 'chown -R finn:users /home/finn/nixos-conf'
   ```

3. **Restore the SOPS age key** (needed on boot to decrypt Wi-Fi, eduroam, and Anki secrets):
   - If you have an existing key backup:
     ```bash
     mkdir -p /mnt/home/finn/.config/sops/age
     cp /path/to/keys.txt /mnt/home/finn/.config/sops/age/keys.txt
     chmod 700 /mnt/home/finn/.config/sops/age
     chmod 600 /mnt/home/finn/.config/sops/age/keys.txt
     nixos-enter --root /mnt -c 'chown -R finn:users /home/finn/.config'
     ```
   - If you are setting up a brand-new key instead, finish booting first and follow the [Sops-nix setup guide](readme.md#setup-sops-nix).

## 7. Unmount and reboot

```bash
umount -R /mnt
cryptsetup close cryptroot
reboot
```

Remove the installation USB, unlock `cryptroot` at the boot prompt, and log in as `finn`. Afterwards, commit your `disko.devices.disk.main.device` change in `~/nixos-conf` (and switch the Git remote to SSH once your SSH keys are restored).
