{ lib, pkgs, ... }:
{
  imports = [
    ./networkmanager-profiles.nix
  ];

  # NetworkManager enables and controls wpa_supplicant over D-Bus.
  networking.networkmanager.wifi.backend = "wpa_supplicant";

  # The hardened service runs as wpa_supplicant, not root.
  sops.secrets =
    lib.genAttrs
      [
        "eduroam/ca_cert.pem"
        "eduroam/client_cert.crt.pem"
        "eduroam/client_cert.key.pem"
      ]
      (_: {
        group = "wpa_supplicant";
        mode = "0640";
      });

  # Expose both the secrets symlink and its generation directory in the sandbox.
  systemd.services.wpa_supplicant.serviceConfig.BindReadOnlyPaths = [
    "/run/secrets"
    "/run/secrets.d"
  ];

  # BindReadOnlyPaths resolves /run/secrets once at service start, so sops-nix
  # pruning the old /run/secrets.d/<gen> directory on switch leaves a running
  # wpa_supplicant with an empty /run/secrets mount until it restarts.
  system.activationScripts.refreshWpaSupplicantSecrets = lib.stringAfter [ "setupSecrets" ] ''
    if [ -d /run/systemd/system ] && ${pkgs.systemd}/bin/systemctl is-active --quiet wpa_supplicant.service; then
      ${pkgs.systemd}/bin/systemctl --no-block try-restart wpa_supplicant.service \
        || echo "warning: failed to restart wpa_supplicant.service after secret rotation" >&2
    fi
  '';
}
