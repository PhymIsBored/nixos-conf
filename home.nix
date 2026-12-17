{
  config,
  osConfig,
  pkgs,
  ...
}:
let
  dotfiles = "${config.home.homeDirectory}/nixos-conf/dotfiles";
  create_symlink = path: config.lib.file.mkOutOfStoreSymlink path;
  hasNvidia = builtins.elem "nvidia" osConfig.services.xserver.videoDrivers;
  configs = {
    foot = "foot";
    ghostty = "ghostty";
    niri = "niri";
    noctalia = "noctalia";
    umbriel = "umbriel";
    nvim = "nvim";
    opencode = "opencode";
    mpv = "mpv";
    yazi = "yazi";
  };

  euroOfficeFonts = pkgs.symlinkJoin {
    name = "euro-office-fonts";
    paths =
      (builtins.filter (
        p:
        let
          pname = p.pname or "";
        in
        pname != "noto-fonts-cjk-sans" && pname != "noto-fonts-cjk-serif"
      ) osConfig.fonts.packages)
      ++ [
        (pkgs.noto-fonts-cjk-sans.override { static = true; })
        (pkgs.noto-fonts-cjk-serif.override { static = true; })
      ];
  };

  euroOfficeFontsDir = pkgs.runCommand "euro-office-fonts-dir" { } ''
    mkdir -p $out
    find -L ${euroOfficeFonts} -type f \( -iname '*.ttf' -o -iname '*.ttc' -o -iname '*.otf' \) -print0 \
      | while IFS= read -r -d "" file; do
          cp -L --update=none "$file" "$out/"
        done
  '';

  # Euro-Office ignores fontconfig and skips symlinks in /usr/share/fonts, and
  # handles static CJK collections more reliably than variable .otf.ttc fonts.
  euroOfficeDesktopEditors = pkgs.euro-office-desktopeditors.override {
    noto-fonts-cjk-sans = pkgs.noto-fonts-cjk-sans.override { static = true; };
    buildFHSEnv =
      f:
      pkgs.buildFHSEnv (
        finalAttrs:
        let
          base = if builtins.isFunction f then f finalAttrs else f;
        in
        base
        // {
          extraBuildCommands = (base.extraBuildCommands or "") + ''
            rm -rf $out/usr/share/fonts
            ln -s ${euroOfficeFontsDir} $out/usr/share/fonts
          '';
        }
      );
  };

  # Plex Desktop 1.115.0 bundles Qt 6.2.4, which predates wp_fractional_scale_v1.
  # Upstream's snap sets DISABLE_WAYLAND=1 in snap.yaml and Plex.sh, which has no
  # effect outside snap's desktop-launch wrapper, and nixpkgs' runScript unsets
  # QT_QPA_PLATFORM before exporting extraEnv. On Wayland, it fails with a fatal
  # wl_surface buffer-scale mismatch on scaled outputs (e.g. DP-3 at scale 1.7
  # tiling to 1125x1266 with integer scale 2) and QtWebEngine EGL_BAD_CONTEXT /
  # SharedImageStub errors on NVIDIA. Force xcb/GLX via XWayland, which Plasma,
  # Umbriel, and Niri (xwayland-satellite) all provide.
  plexDesktop = pkgs.plex-desktop.override {
    extraEnv = {
      QT_QPA_PLATFORM = "xcb";
    };
  };
in
{
  home.username = "finn";
  home.homeDirectory = "/home/finn";
  home.stateVersion = "26.05";

  ## config files ###############################################################

  xdg.configFile =
    builtins.mapAttrs (name: subpath: {
      source = create_symlink "${dotfiles}/${subpath}";
      recursive = true;
    }) configs
    // {
      "fcitx5/config".text = ''
        [Hotkey/TriggerKeys]
        0=Super+space
        1=Zenkaku_Hankaku
        2=Hangul

        [Behavior]
        ActiveByDefault=False
      '';
      "fcitx5/profile".text = ''
        [Groups/0]
        Name=Default
        Default Layout=de
        # The first item is the inactive default; DefaultIM is the active IM.
        DefaultIM=mozc

        [Groups/0/Items/0]
        Name=keyboard-de-nodeadkeys

        [Groups/0/Items/1]
        Name=mozc

        [GroupOrder]
        0=Default
      '';
      # use mpv conf for jellyfin-mpv-shim
      "jellyfin-mpv-shim/mpv.conf" =
        if hasNvidia then
          {
            # Work around an NVIDIA 620.xx Vulkan Wayland WSI bug where the
            # driver leaks wp_color_management_surface_v1 when jellyfin-mpv-shim's
            # idle browse window recreates its swapchain for video playback
            # (causing VK_ERROR_SURFACE_LOST_KHR). Scoped to jellyfin-mpv-shim on
            # NVIDIA hosts so standalone mpv and AMD hosts keep Vulkan.
            text = ''
              include=${dotfiles}/mpv/mpv.conf
              gpu-api=opengl
            '';
          }
        else
          {
            source = create_symlink "${dotfiles}/mpv/mpv.conf";
          };
      "jellyfin-mpv-shim/input.conf".source = create_symlink "${dotfiles}/mpv/input.conf";
      "jellyfin-mpv-shim/scripts".source = create_symlink "${dotfiles}/mpv/scripts";
      "jellyfin-mpv-shim/script-opts".source = create_symlink "${dotfiles}/mpv/script-opts";
      "jellyfin-mpv-shim/fonts".source = create_symlink "${dotfiles}/mpv/fonts";
    };

  # Provide a Nix-built Tree-sitter Nix grammar (replaces a vendored nix.so that
  # linked against a missing non-NixOS libstdc++.so.6).
  xdg.dataFile."nvim/site/parser/nix.so".source =
    "${pkgs.tree-sitter-grammars.tree-sitter-nix}/parser";

  home.file.".hermes/config.yaml".source = create_symlink "${dotfiles}/hermes/config.yaml";
  # Antigravity config split (see dotfiles/gemini/README.md):
  # - ~/.gemini/config/{config.json,hooks.json,hooks} are symlinked directly to dotfiles;
  #   config.json uses force = true because Antigravity replaces symlinks on save.
  # - ~/.gemini/antigravity-cli/settings.json is intentionally NOT symlinked so agy can
  #   persist mutable state (trustedWorkspaces, model); declarative CLI policy is loaded
  #   per session via the `agy --settings` alias in dotfiles/bash/bashrc.
  home.file.".gemini/config/config.json" = {
    source = create_symlink "${dotfiles}/gemini/config/config.json";
    force = true;
  };
  home.file.".gemini/config/hooks.json".source =
    create_symlink "${dotfiles}/gemini/config/hooks.json";
  home.file.".gemini/config/hooks".source = create_symlink "${dotfiles}/gemini/config/hooks";

  ## programs ###################################################################
  programs.anki = {
    enable = true;
    package = pkgs.anki;
    language = "en_US";
    theme = "dark";
    addons = with pkgs.ankiAddons; [
      review-heatmap
      fsrs4anki-helper
      image-occlusion-enhanced
      (pkgs.anki-utils.buildAnkiAddon (finalAttrs: {
        pname = "kanji-colorizer";
        # To update: pin src.rev to the latest main commit at
        # https://github.com/cayennes/kanji-colorize and update version's date
        # (and upstream version from pavement.py, if changed). Set src.hash to
        # pkgs.lib.fakeHash, rebuild, then replace it with the reported "got" hash.
        # Also check kanjicolorizer/data/kanjivg at that commit: if its submodule
        # revision changed, update kanjiVG.rev and regenerate its hash the same way.
        # Rebuild with: nix build --no-link .#nixosConfigurations.lapnix.config.home-manager.users.finn.home.activationPackage
        version = "0.12-unstable-2026-07-30";
        src = pkgs.fetchFromGitHub {
          owner = "cayennes";
          repo = "kanji-colorize";
          rev = "f0a65bc8d7826f3485909d08fa65a9d280d08400";
          hash = "sha256-YxKMPn0+MZKKz0KHJLPHJQxYsIajYpuzwgWEUaHZt9I=";
        };
        # Fetch the pinned submodule over HTTPS (upstream uses an SSH URL).
        kanjiVG = pkgs.fetchFromGitHub {
          owner = "KanjiVG";
          repo = "kanjivg";
          rev = "93934ee1e4a0e37cda6f19ac111208d5327b1d9e";
          hash = "sha256-hJbaXHsoxkXDuoRQHzCDhXycCyqhyVRh5WZe4eMgUd0=";
        };
        sourceRoot = "${finalAttrs.src.name}/anki";
        # Upstream's release bundles the library and its KanjiVG submodule
        # alongside the Anki entry point; neither is in anki/ itself.
        postUnpack = ''
          cp -r "$sourceRoot/../kanjicolorizer" "$sourceRoot/kanjicolorizer"
          chmod -R u+w "$sourceRoot/kanjicolorizer"
          mkdir -p "$sourceRoot/kanjicolorizer/data/kanjivg"
          cp -r "$kanjiVG/kanji" "$sourceRoot/kanjicolorizer/data/kanjivg/kanji"
          cp -r "$sourceRoot/../licenses" "$sourceRoot/kanjicolorizer/licenses"
          chmod -R u+w "$sourceRoot/kanjicolorizer"
        '';
      }))
    ];
    profiles."finn".sync = {
      # Keep the sync username and key outside Anki's Home Manager-managed,
      # read-only prefs21.db. The sync key is a token, NOT the account password.
      usernameFile = osConfig.sops.secrets."anki/username".path;
      keyFile = osConfig.sops.secrets."anki/sync-key".path;
    };
  };

  programs.bash = {
    enable = true;
    initExtra = ''
      source "${dotfiles}/bash/bashrc"
    '';
    sessionVariables = {
      EDITOR = "nvim";
    };
  };

  programs.direnv = {
    enable = true;
    enableBashIntegration = true;
    nix-direnv.enable = true;
  };

  programs.firefox = {
    enable = true;
    profiles.default = {
      settings = {
        "ui.systemUsesDarkTheme" = 1;
        "browser.theme.content-theme" = 2; # 0: Dark, 1: Light, 2: System
        "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
        "general.autoScroll" = true;
        "sidebar.verticalTabs" = true;
        "sidebar.verticalTabs.dragToPinPromo.dismissed" = true;
        "sidebar.visibility" = "expand-on-hover";
      };
    };
    policies = {
      ExtensionSettings =
        with builtins;
        let
          extension = shortId: uuid: {
            name = uuid;
            value = {
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/${shortId}/latest.xpi";
              installation_mode = "normal_installed";
            };

          };

        in
        listToAttrs [
          (extension "bitwarden-password-manager" "{446900e4-71c2-419f-a6a7-df9c091e268b}")
          (extension "darkreader" "addon@darkreader.org")
          (extension "privacy-badger17" "jid1-MnnxcxisBPnSXQ@jetpack")
          (extension "ublock-origin" "uBlock0@raymondhill.net")
          (extension "videospeed" "{7be2ba16-0f1e-4d93-9ebc-5164397477a9}")
        ];
    };
  };

  programs.git = {
    enable = true;
    settings = {
      core.pager = "less -R";
    };
    includes = [
      {
        condition = "gitdir:${config.home.homeDirectory}/nixos-conf/.git";
        contents.hook."pre-commit.pre-commit" = {
          event = "pre-commit";
          command = "${pkgs.pre-commit}/bin/pre-commit hook-impl --hook-type pre-commit --";
        };
      }
    ];
  };

  programs.vesktop = {
    enable = true;

    vencord.settings = {
      autoUpdate = false;
      autoUpdateNotification = true;
      notifyAboutUpdates = true;

      plugins = {
        ClearURLs.enabled = true;
        FixYoutubeEmbeds.enabled = true;
      };
    };
  };

  programs.vscode = {
    enable = true;
    package = pkgs.vscode.fhs; # Allow vscode to manage itself, for settings sync
  };

  ## packages ###################################################################
  home.packages = with pkgs; [
    antigravity-cli
    antigravity-hub
    audacity
    betterleaks
    btop
    calibre
    chromium
    clock-rs
    darktable
    densify # wrapper around ghostscript
    euroOfficeDesktopEditors
    gcc
    ghostscript
    gimp
    osConfig.services.hermes-agent.package
    jellyfin-mpv-shim
    josm
    julia
    libjxl
    libreoffice
    mpv
    naps2
    nil
    nixfmt
    nodejs
    obsidian
    openai-whisper
    opencode
    openvpn3
    pandoc
    pdfarranger
    plexDesktop
    pre-commit
    python3
    ripgrep
    ruff
    shellcheck
    shfmt
    signal-desktop
    sops
    spotify
    thunderbird
    treefmt
    yazi
  ];
}
