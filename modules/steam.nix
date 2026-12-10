{ pkgs, ... }:

{
  programs.steam = {
    enable = true;
    gamescopeSession.enable = false;
    extraCompatPackages = with pkgs; [
      proton-ge-bin
      dwproton-bin
    ];
    localNetworkGameTransfers.openFirewall = true;
    remotePlay.openFirewall = true;
  };

  programs.gamescope = {
    enable = true;
    enableWsi = true;
    capSysNice = true;
  };

  programs.gamemode = {
    enable = true;
    enableRenice = true;
    settings = {
      general = {
        desiredgov = "performance";
        renice = 10;
        ioprio = 0;
        inhibit_screensaver = 1;
        disable_splitlock = 1;
      };
    };
  };

  users.users.finn.extraGroups = [ "gamemode" ];

  environment.systemPackages = with pkgs; [
    mangohud
    protontricks
    protonup-qt
    r2modman
  ];
}
