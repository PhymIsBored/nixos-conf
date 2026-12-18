{ pkgs, ... }:

{
  virtualisation.libvirtd = {
    enable = true;

    qemu = {
      package = pkgs.qemu_kvm;
      swtpm.enable = true;
    };
  };

  programs.virt-manager.enable = true;
  programs.dconf.enable = true;

  # Redirect USB devices into guests using SPICE.
  virtualisation.spiceUSBRedirection.enable = true;

  # Required with networking.nftables.enable = true: libvirt's own nftables
  # table accepting virbr0 DNS/DHCP does not bypass nixos-fw's input chain
  # (policy drop), so guests need explicit ports on virbr0.
  networking.firewall.interfaces."virbr0" = {
    allowedTCPPorts = [
      53
    ];
    allowedUDPPorts = [
      67
      53
    ];
  };

  environment.systemPackages = with pkgs; [
    virt-viewer
  ];

  users.users.finn.extraGroups = [ "libvirtd" ];
}
