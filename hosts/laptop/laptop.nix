{
  config,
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

  networking = {
    hostName = "lapnix"; # Define your hostname.
    eduroam = {
      clientCertFile = ../../secrets/eduroam_client_cert_1.crt.pem;
      clientKeyFile = ../../secrets/eduroam_client_cert_1.key.pem;
    };
  };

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

  # Keep the keyboard backlight on at level 1 (0-3) after boot and wake from sleep.
  # asusd does not manage the backlight on the UM3406KA; it is exposed via sysfs.
  systemd.services.kbd-backlight-default = {
    description = "Set default ASUS keyboard backlight brightness";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-backlight@leds:asus::kbd_backlight.service" ];
    unitConfig.ConditionPathExists = "/sys/class/leds/asus::kbd_backlight/brightness";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.bash}/bin/bash -c 'echo 1 > /sys/class/leds/asus::kbd_backlight/brightness'";
    };
  };

  powerManagement.resumeCommands = ''
    if [ -w /sys/class/leds/asus::kbd_backlight/brightness ]; then
      echo 1 > /sys/class/leds/asus::kbd_backlight/brightness
    fi
  '';
}
