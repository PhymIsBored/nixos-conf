{ config, pkgs, ... }:

{
  home-manager.users.finn.programs.lutris = {
    enable = true;
    # Include 32-bit + 64-bit GameMode/MangoHud libraries in Lutris's multiArch FHS env
    # so 32-bit Windows launchers/games (e.g. Ubisoft Connect) can preload them cleanly.
    package = pkgs.lutris.override {
      extraLibraries = p: [
        p.gamemode.lib
        p.mangohud
      ];
    };
    steamPackage = if config.programs.steam.enable then config.programs.steam.package else null;
    extraPackages = with pkgs; [
      gamemode
      gamescope
      mangohud
      umu-launcher
      winetricks
    ];
    protonPackages = with pkgs; [
      proton-ge-bin
      dwproton-bin
    ];
    winePackages = with pkgs; [
      wineWow64Packages.stagingFull
    ];
  };
}
