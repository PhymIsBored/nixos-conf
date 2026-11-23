{
  config,
  inputs,
  pkgs,
  lib,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    #../../modules/wifi_iwd.nix
    ../../modules/wifi_wpa.nix
    ../../modules/steam.nix
    ../../modules/netbird.nix
  ];

  disko.devices.disk.main.device = "/dev/disk/by-id/REPLACE_WITH_YOUR_DISK_ID";

  networking.hostName = "lapnix"; # Define your hostname.

  services.asusd = {
    enable = true;
    asusdConfig.text = ''
      (
          charge_control_end_threshold: 80,
          base_charge_control_end_threshold: 80,
          disable_nvidia_powerd_on_battery: true,
          ac_command: "",
          bat_command: "",
          platform_profile_linked_epp: true,
          platform_profile_on_battery: Quiet,
          change_platform_profile_on_battery: true,
          platform_profile_on_ac: Performance,
          change_platform_profile_on_ac: true,
          profile_quiet_epp: Power,
          profile_balanced_epp: BalancePower,
          profile_custom_epp: Performance,
          profile_performance_epp: Performance,
          ac_profile_tunings: {},
          dc_profile_tunings: {
              Quiet: (
                  enabled: false,
                  group: {},
              ),
          },
          armoury_settings: {},
      )
    '';
  };

  environment.systemPackages = [
    inputs.imgdedup.packages.${pkgs.stdenv.hostPlatform.system}.dl
  ];
}
