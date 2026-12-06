{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.deadband;
in
{
  options.programs.deadband = {
    enable = lib.mkEnableOption "Deadband configuration app and udev rules for GameSir controllers";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./deadband/package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./deadband/package.nix { }";
      description = "Deadband package to install along with its 70-* uaccess udev rules.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    services.udev.packages = [ cfg.package ];
  };
}
