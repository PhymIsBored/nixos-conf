{ pkgs, lib, ... }:
{
  programs.umbriel = {
    enable = true;
    # 1. Replicate KWin's global Xwayland scale (render at max output scale and
    #    downscale on lower-DPI monitors) and publish Xft.dpi in RESOURCE_MANAGER
    #    so non-XSETTINGS X11 apps scale consistently across lazy Xwayland restarts.
    # 2. Resolve directional/cyclic cross-output focus and move actions from the
    #    keyboard-focused window's output (falling back to the pointer output
    #    when nothing holds seat focus) so resting the mouse on another monitor
    #    cannot skip over monitors.
    package = pkgs.umbriel.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [
        ./umbriel/xwayland-uniform-scale.patch
        ./umbriel/output-actions-follow-seat-focus.patch
      ];
    });
  };

  # Keep plasma as the SDDM default session alongside Niri and Umbriel.
  services.displayManager.defaultSession = "plasma";

  # KWallet must be the only Secret Service provider: gnome-keyring races
  # ksecretd for org.freedesktop.secrets, and its D-Bus activation file lets it
  # start and win at login no matter what PAM does. Keep gcr-ssh-agent enabled
  # explicitly so SSH keys live in KWallet instead of the gnome login keyring.
  services.gnome.gnome-keyring.enable = lib.mkForce false;
  services.gnome.gcr-ssh-agent.enable = true;

  # Route XDG Secret portal requests under Umbriel to KWallet while preserving
  # the upstream umbriel-portals.conf defaults (since setting xdg.portal.config
  # generates /etc/xdg/xdg-desktop-portal/umbriel-portals.conf and shadows the
  # package's file).
  xdg.portal = {
    extraPortals = [ pkgs.kdePackages.kwallet ];
    config.umbriel = {
      default = [
        "umbriel"
        "gtk"
      ];
      "org.freedesktop.impl.portal.FileChooser" = [
        "luciole"
        "gtk"
      ];
      "org.freedesktop.impl.portal.Secret" = lib.mkForce [ "kwallet" ];
    };
  };

  # Unlock KWallet from SDDM's PAM credentials once Umbriel's Wayland socket is
  # up and before graphical-session.target services can race to D-Bus-activate a
  # non-PAM ksecretd. Bound to umbriel.service so it never runs under Plasma or
  # Niri. Keep systemd --user's XDG_CURRENT_DESKTOP at `umbriel` (not
  # `umbriel:KDE`) so KDE-only XDG autostart entries (DiscoverNotifier,
  # plasma-fallback-session-restore, kwrited) do not launch inside Umbriel;
  # user-spawned apps receive `umbriel:KDE` via dotfiles/umbriel/config.toml
  # and dotfiles/bash/bashrc.
  systemd.user.services.umbriel-kwallet-pam = {
    description = "Unlock KWallet from PAM credentials (umbriel)";
    wantedBy = [ "umbriel.service" ];
    after = [ "umbriel.service" ];
    before = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.kdePackages.kwallet-pam}/libexec/pam_kwallet_init";
      Slice = "background.slice";
    };
  };

  # DDC/CI brightness for external monitors (Noctalia's opt-in ddcutil backend).
  hardware.i2c.enable = true;

  environment.systemPackages = with pkgs; [
    ddcutil
    noctalia
  ];
}
