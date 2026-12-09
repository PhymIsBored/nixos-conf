{ pkgs, ... }:
let
  username = "finn";

  btrfsMountOptions = [
    "compress=zstd"
    "noatime"
  ];
in
{
  # Each host sets `disko.devices.disk.main.device` to its target disk path.
  disko.devices.disk.main = {
    type = "disk";

    content = {
      type = "gpt";

      partitions = {
        ESP = {
          size = "2G";
          type = "EF00";

          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };

        encrypted = {
          size = "100%";

          content = {
            type = "luks";
            name = "cryptroot";
            extraFormatArgs = [
              "--type"
              "luks2"
            ];
            settings = {
              allowDiscards = true;
              bypassWorkqueues = true;
            };

            content = {
              type = "btrfs";
              extraArgs = [ "-f" ];

              subvolumes = {
                "@" = {
                  mountpoint = "/";
                  mountOptions = btrfsMountOptions;
                };

                "@nix" = {
                  mountpoint = "/nix";
                  mountOptions = btrfsMountOptions;
                };

                "@home" = {
                  mountpoint = "/home";
                  mountOptions = btrfsMountOptions;
                };

                "@snapshots" = {
                  mountpoint = "/.snapshots";
                  mountOptions = btrfsMountOptions;
                };

                "@home-snapshots" = {
                  mountpoint = "/home/.snapshots";
                  mountOptions = btrfsMountOptions;
                };

                "@steam" = {
                  mountpoint = "/home/${username}/.local/share/Steam";
                  mountOptions = btrfsMountOptions;
                };
              };
            };
          };
        };
      };
    };
  };

  # Required because sops.age.keyFile lives inside /home/${username}/.config/sops/age/keys.txt
  fileSystems."/home".neededForBoot = true;

  zramSwap.enable = true;

  services.btrfs.autoScrub.enable = true;

  # Ensure user ownership on directories that systemd/disko may create as root
  # when mounting the @steam subvolume inside /home/${username}. Runs as a
  # systemd oneshot after @steam is mounted (rather than in stage-2 activation
  # scripts, which run before non-neededForBoot mounts, or systemd-tmpfiles,
  # which rejects CHASE_SAFE user->root path transitions).
  systemd.services.fix-steam-subvolume-ownership = {
    description = "Fix ownership on @steam Btrfs subvolume mountpoint hierarchy";
    after = [ "local-fs.target" ];
    before = [
      "systemd-user-sessions.service"
      "home-manager-${username}.service"
    ];
    wantedBy = [ "multi-user.target" ];
    unitConfig.RequiresMountsFor = "/home/${username}/.local/share/Steam";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "fix-steam-subvolume-ownership" ''
        set -euo pipefail
        for dir in \
          "/home/${username}" \
          "/home/${username}/.local" \
          "/home/${username}/.local/share" \
          "/home/${username}/.local/share/Steam"; do
          if [ ! -L "$dir" ] && [ -d "$dir" ] && [ "$(${pkgs.coreutils}/bin/stat -c '%u' "$dir")" = "0" ]; then
            ${pkgs.coreutils}/bin/chown ${username}:users "$dir"
          fi
        done
        if [ ! -L "/home/${username}" ] && [ -d "/home/${username}" ] \
          && [ "$(${pkgs.coreutils}/bin/stat -c '%a' "/home/${username}")" = "755" ]; then
          ${pkgs.coreutils}/bin/chmod 0700 "/home/${username}"
        fi
      '';
    };
  };
}
