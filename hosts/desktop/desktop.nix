{
  config,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ../../modules/disko-btrfs-luks.nix
    ../../modules/nvidia.nix
    ../../modules/wifi_iwd.nix
    ../../modules/steam.nix
    ../../modules/lutris.nix
    ../../modules/docker.nix
    ../../modules/netbird.nix
    ../../modules/faf.nix
    ../../modules/bar-native.nix
    ../../modules/deadband.nix
    ../../modules/virtualisation.nix
    ../../modules/speech-transcription.nix
    ../../modules/speech-tts.nix
  ];

  disko.devices.disk.main.device = "/dev/disk/by-id/nvme-CT4000T700SSD3_2515E9B4E596";
  fileSystems."/mnt/archive" = {
    device = "/dev/disk/by-uuid/187823E97823C47A";
    fsType = "ntfs3";
    options = [
      "rw"
      "uid=1000"
      "gid=100"
      "umask=022"
      "exec"
      "iocharset=utf8"
      "windows_names"
      "prealloc"
      "nofail"
    ];
  };

  # Ensure /mnt is traversable by non-root users when systemd auto-creates the mount point.
  systemd.tmpfiles.rules = [
    "d /mnt 0755 root root -"
  ];

  networking = {
    hostName = "desknix";
    eduroam = {
      clientCertFile = ../../secrets/eduroam_client_cert_2.crt.pem;
      clientKeyFile = ../../secrets/eduroam_client_cert_2.key.pem;
    };
    firewall = {
      interfaces.${config.services.netbird.clients.default.interface}.allowedTCPPorts = [
        1234 # lmstudio (NetBird)
      ];
      # Allow local LAN clients to reach LM Studio without exposing TCP 1234 globally (e.g. over public IPv6).
      extraInputRules = ''
        ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } tcp dport 1234 accept comment "lmstudio (LAN IPv4)"
        ip6 saddr { fc00::/7, fe80::/10 } tcp dport 1234 accept comment "lmstudio (LAN IPv6)"
      '';
    };
    interfaces.enp8s0.wakeOnLan.enable = true;
  };

  services.openssh = {
    enable = false;
    openFirewall = false;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "finn" ];
      MaxAuthTries = 3;
      PerSourcePenalties = "crash:3600s authfail:3600s max:86400s";
    };
  };

  environment.etc."xdg/powerdevilrc".text = ''
    [AC][SuspendAndShutdown]
    AutoSuspendAction=0
  '';

  programs.coolercontrol.enable = true;
  boot.kernelModules = [ "nct6687" ]; # ASROCK B850 livemixer wifi fan control chip
  boot.extraModulePackages = [ config.boot.kernelPackages.nct6687d ];
  # The NCT6686D I/O range is reserved by the board's ACPI firmware.
  boot.kernelParams = [ "acpi_enforce_resources=lax" ];
  # Load nvidia-drm before amdgpu so the discrete GPU always claims DP-1..3 and
  # HDMI-A-1 instead of racing with the Ryzen iGPU at boot and renumbering DRM
  # connectors (which breaks connector-keyed configs like Noctalia wallpapers).
  boot.extraModprobeConfig = ''
    softdep amdgpu pre: nvidia-drm
  '';

  # Desktop uses a discrete NVIDIA GPU; disable GameMode's iGPU/CPU power heuristic.
  programs.gamemode.settings.general.igpu_power_threshold = -1;

  programs.faf = {
    enable = true;
    directory = "faf-linux";
  };

  programs.bar-native.enable = true;

  programs.deadband.enable = true;

  # Grant local seat users WebSerial access to Espressif USB-Serial/JTAG devices
  # (e.g. AirGradient). Installed at priority 70 via services.udev.packages rather
  # than services.udev.extraRules (99-local.rules) so TAG+="uaccess" runs before
  # 73-seat-late.rules applies the ACL.
  services.udev.packages = [
    (pkgs.writeTextFile {
      name = "espressif-udev-rules";
      destination = "/lib/udev/rules.d/70-espressif.rules";
      text = ''
        ACTION!="remove", SUBSYSTEM=="tty", ATTRS{idVendor}=="303a", ATTRS{idProduct}=="1001", TAG+="uaccess"
      '';
    })
  ];

  environment.systemPackages = with pkgs; [
    liquidctl
    lm_sensors
    lmstudio
    nvtop
  ];
}
