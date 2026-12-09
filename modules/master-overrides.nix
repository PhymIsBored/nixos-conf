# Override selected packages from `nixpkgs-master` (dotted attr paths supported).
#
# Usage in `imports`:
#   # Override and install in `environment.systemPackages`:
#   (import ./modules/master-overrides.nix [ "foo" "pkgSet.bar" ] { })
#
#   # Override only (when the package is already added elsewhere):
#   (import ./modules/master-overrides.nix [ "lmstudio" ] { addToSystemPackages = false; })
packages:
{
  addToSystemPackages ? true,
}:
{
  inputs,
  pkgs,
  lib,
  ...
}:

let
  paths = map (name: lib.splitString "." name) packages;
in
{
  nixpkgs.overlays = [
    (
      final: prev:
      let
        master = import inputs.nixpkgs-master {
          inherit (prev.stdenv.hostPlatform) system;
          config = prev.config;
        };
        topKeys = lib.unique (map builtins.head paths);
        base = lib.genAttrs topKeys (k: prev.${k} or { });
      in
      lib.updateManyAttrsByPath (map (path: {
        inherit path;
        update = _: lib.getAttrFromPath path master;
      }) paths) base
    )
  ];

  environment.systemPackages = lib.optionals addToSystemPackages (
    map (path: lib.getAttrFromPath path pkgs) paths
  );
}
