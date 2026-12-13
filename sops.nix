{ config, lib, ... }:
let
  eduroamCfg = config.networking.eduroam;
in
{
  options.networking.eduroam = {
    clientCertFile = lib.mkOption {
      type = lib.types.path;
      description = "SOPS-encrypted PEM client certificate file (.crt.pem) for eduroam and UPB VPN.";
    };

    clientKeyFile = lib.mkOption {
      type = lib.types.path;
      description = "SOPS-encrypted PEM client private key file (.key.pem) for eduroam and UPB VPN.";
    };
  };

  config = {
    assertions = [
      {
        assertion = builtins.pathExists eduroamCfg.clientCertFile;
        message = "Missing eduroam client certificate: ${toString eduroamCfg.clientCertFile} (encrypt with SOPS and `git add` it for Nix flakes).";
      }
      {
        assertion = builtins.pathExists eduroamCfg.clientKeyFile;
        message = "Missing eduroam client key: ${toString eduroamCfg.clientKeyFile} (encrypt with SOPS and `git add` it for Nix flakes).";
      }
    ];

    sops = {
      defaultSopsFile = ./secrets/secrets.yaml;
      defaultSopsFormat = "yaml";
      age.keyFile = "/home/finn/.config/sops/age/keys.txt";
      secrets = {
        "eduroam/identity" = { };
        "eduroam/client_cert.crt.pem" = {
          sopsFile = eduroamCfg.clientCertFile;
          format = "binary";
          mode = lib.mkDefault "0600";
        };
        "eduroam/client_cert.key.pem" = {
          sopsFile = eduroamCfg.clientKeyFile;
          format = "binary";
          mode = lib.mkDefault "0600";
        };
        "eduroam/ca_cert.pem" = {
          sopsFile = ./secrets/eduroam_ca_cert.pem;
          format = "binary";
          mode = lib.mkDefault "0600";
        };
        "eduroam/upb_vpn_ca.pem" = {
          sopsFile = ./secrets/upb_vpn_ca.pem;
          format = "binary";
          mode = lib.mkDefault "0600";
        };
        "finnsWlan5G/psk" = { };
        "finnsHotspot/psk" = { };
        "Unifi/psk" = { };
        "anki/username" = {
          owner = "finn";
          mode = "0400";
        };
        "anki/sync-key" = {
          owner = "finn";
          mode = "0400";
        };
        "act/private-key" = { };
        "act/wireguard-peer" = { };
        "act/endpoint" = { };
        "act/preshared-key" = { };
        "act/ipv4_address1" = { };
        "act/ipv4_dns" = { };
        "act/ipv6_address1" = { };
        "act/ipv6_dns" = { };
      };
    };
  };
}
