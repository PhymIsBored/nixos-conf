# Modules

[< back to readme](readme.md)

## Local transcription

`modules/speech-transcription.nix` installs `transcribe` on the desktop:

```bash
transcribe speed recording.webm --format srt --output recording.srt
transcribe accuracy recording.webm --language Japanese --format srt --output recording.srt
transcribe accuracy recording.webm --language English --format json --output recording.json
```

`speed` uses Parakeet TDT 0.6B v3 int8 (25 European languages) with nixpkgs's
CUDA-enabled `sherpa-onnx` package. `accuracy` uses the original Qwen3-ASR **1.7B**
checkpoint in BF16 on CUDA. GPU is the default; `--device cpu` is explicit.
The command rejects detected CUDA-to-CPU fallback instead of silently continuing.
Some ONNX operators can still run on CPU within an otherwise GPU session.

Outputs: `text`, `json` (word spans and subtitle cues), `srt`, and `vtt`.
Parakeet returns native token timings, grouped into words. Qwen uses the separate
Qwen3-ForcedAligner 0.6B for timestamped formats; this is not the smaller ASR
model. Japanese and English alignment are supported, but the aligner does not
cover every Qwen ASR language. Cue boundaries use actual model timings, not
fixed chunk durations. Japanese cue text follows the aligner's tokenization,
which can remove punctuation.

`--limit-seconds 60` provides a short test. Audio is processed in 60-second chunks
by default (`--chunk-seconds 1..120`), with absolute timestamps across chunks.
Chunks do not overlap, so a word crossing a boundary can be lost or split.
Speaker labels/diarization are not included.

The Qwen runtime uses a Nix FHS environment and hash-locked Python wheels from
`modules/speech-requirements.lock`, not a fully Nix-store-built Python closure.
First accuracy use installs the pinned environment under
`${XDG_DATA_HOME:-~/.local/share}/transcription/qwen-venv` and downloads pinned
Hugging Face checkpoints to the normal Hugging Face cache. Later runs reuse both;
no audio is sent to an API. Set `TRANSCRIBE_STATE_DIR` to override the environment
location and `HF_HOME` to override the model cache. Installation needs network
access initially. Model revision IDs are pinned in `speech-transcribe.py`.

```bash
nix eval .#nixosConfigurations.desknix.config.system.build.toplevel.drvPath
```

## Local text-to-speech

`modules/speech-tts.nix` installs `tts` on the desktop:

```bash
tts "Text to speak" --output speech.wav
tts --input script.txt --output speech.wav --language English --speaker ryan
tts --list-speakers
```

Qwen3-TTS 1.7B CustomVoice (Apache-2.0), revision-pinned in `speech-tts.py`, in BF16
on CUDA with the model's preset speakers (no cloning). CUDA is default; `--device cpu`
is explicit. Long input is split at sentence boundaries and joined with short pauses.

It has its own hash-locked environment, separate from the transcription one, under
`${XDG_DATA_HOME:-~/.local/share}/tts/qwen-tts-venv` (`TTS_STATE_DIR` overrides).
First use installs it and downloads the checkpoint into the Hugging Face cache.

```bash
nix eval .#nixosConfigurations.desknix.config.system.build.toplevel.drvPath
```

## Wi-Fi backends

Import exactly one Wi-Fi module in the host configuration:

```nix
imports = [ ../../modules/wifi_iwd.nix ]; # iwd
# imports = [ ../../modules/wifi_wpa.nix ]; # wpa_supplicant
```

Both use NetworkManager and import `modules/networkmanager-profiles.nix` for the
same SOPS-managed Wi-Fi and VPN profiles. NetworkManager and its OpenVPN plugin
are enabled in `base.nix`; the secrets are declared in `sops.nix`. Each host
passes its own SOPS-encrypted eduroam/UPB VPN client certificate and key via
`networking.eduroam.clientCertFile` and `networking.eduroam.clientKeyFile`
(`lapnix` uses `_1`, `desknix` uses `_2`).

The iwd module loads `pkcs8_key_parser` for eduroam and currently retains the
`eduroam.8021x` template until NetworkManager-only provisioning is tested on
campus. The WPA module selects NetworkManager's `wpa_supplicant` backend and gives
the hardened service read access to the eduroam PEM certificates and private key
(and restarts `wpa_supplicant` when sops-nix rotates `/run/secrets.d`).
No host-specific settings need changing when switching the import.

## BAR Native

Launch it with `bar-native` or the
**Beyond All Reason (Native)** desktop entry. Both the Lobby and its downloaded
engines run outside FHS, using the host graphics driver without forcing X11 or
PRIME offload.

To enable it on another `x86_64-linux` host:

```nix
imports = [ ../../modules/bar-native.nix ];
programs.bar-native.enable = true;
```

The module and packaging are self-contained under `modules/bar-native.nix` and
`modules/bar-native/`. The package uses the host's `pkgs`, with no new flake
inputs or Nixpkgs pin. The unfree assets are covered by the existing policy in
`base.nix`.

Close any other BAR Lobby instance before launching. The native Lobby reuses the
existing assets under `$XDG_DATA_HOME/BeyondAllReason/assets` (defaulting to
`~/.local/share/BeyondAllReason/assets`) and state under
`$XDG_STATE_HOME/BeyondAllReason` (defaulting to `~/.local/state/BeyondAllReason`).
Set `BAR_STATE_PATH` for separate settings/state and `BAR_ASSETS_PATH` for separate
content; shared assets remain writable by the Lobby.

`runtime.nix` invokes downloaded engines and `pr-downloader` through Nix's ELF
loader and library paths, without modifying downloaded binaries. The Lobby's
`--isolation` flag is retained: it controls engine content directories, not an FHS
sandbox. `hardware.graphics` is enabled, but the module does not configure the
GPU driver, enable `nix-ld`, or disable Electron's sandbox.

Update the Lobby version and AppImage hash in `modules/bar-native/package.nix`,
not through its in-app updater. `programs.bar-native.package` can override the
package. The build checks the expected upstream child-process imports and runs
the adapter unit tests in `checkPhase`, so an upstream bundle change fails
rather than silently bypassing the native runtime.

Validate the adapter and build the enabled package without activating the system:

```bash
nix flake check
node --test modules/bar-native/tests/native-spawn.test.cjs
nix build .#nixosConfigurations.desknix.config.programs.bar-native.package --no-link
```

The original standalone package was tested loading a local skirmish through the
Lobby on NVIDIA/Wayland. Actual multiplayer, fresh downloads and extended gameplay
remain untested.

## Hermes Brain (`modules/hermes-brain.nix`)

Synchronizes `~/.hermes-brain` (`skills/` and `memories/`) across `lapnix`,
`desknix`, and `finn_server` (introducer) via Syncthing in additive-only mode
(`overrideDevices = false`, `overrideFolders = false`).

- Home Manager symlinks `~/.hermes/memories` to `~/.hermes-brain/memories` and
  migrates any pre-existing local files on first activation.
- A user `systemd.path` unit (`hermes-brain-conflict-merge`) watches
  `~/.hermes-brain/memories` for `*.sync-conflict-*.md` files, automatically
  merges `§`-delimited entries within the character limits configured in
  `~/.hermes/config.yaml`, and sends a desktop notification (`notify-send`) when
  a conflict exceeds the limit or cannot be merged automatically.

## Niri + Noctalia (`modules/niri.nix`)

Enables the `niri` Wayland compositor alongside Plasma 6 (keeping `plasma` as
SDDM's default session):

- Disables `gnome-keyring` so KWallet (`ksecretd`) is the sole Secret Service
  provider, routes the XDG Secret portal under Niri to `kwallet`, enables
  `gcr-ssh-agent`, and runs `niri-kwallet-pam.service` to unlock KWallet from
  SDDM's PAM credentials at session start.
- Enables `hardware.i2c` and installs `ddcutil`, `noctalia`, and
  `xwayland-satellite` for external monitor brightness and X11 app support.
- Compositor and shell configs live in `dotfiles/niri/config.kdl` and
  `dotfiles/noctalia/config.toml`.

## Umbriel + Noctalia (`modules/umbriel.nix`)

Enables the `umbriel` Wayland compositor alongside Niri and Plasma 6 (keeping
`plasma` as SDDM's default session):

- Disables `gnome-keyring` so KWallet (`ksecretd`) is the sole Secret Service
  provider, preserves `umbriel-portals.conf` defaults while routing the XDG Secret
  portal under Umbriel to `kwallet`, enables `gcr-ssh-agent`, and runs
  `umbriel-kwallet-pam.service` to unlock KWallet from SDDM's PAM credentials at
  session start (leaving `systemd --user`'s `XDG_CURRENT_DESKTOP` at `umbriel` so
  KDE-only XDG autostart entries do not launch; user-spawned apps get
  `umbriel:KDE`, `KDE_SESSION_VERSION=6`, and `NIXOS_OZONE_WL=1` via
  `dotfiles/umbriel/config.toml` and `dotfiles/bash/bashrc`).
- Enables `hardware.i2c` and installs `ddcutil` and `noctalia` (XWayland is
  built into Umbriel).
- Patches `programs.umbriel.package` with:
  - `modules/umbriel/xwayland-uniform-scale.patch` so `xwayland_native_resolution`
    scales all Xwayland outputs uniformly by the maximum output scale (1:1 native
    on `AW2725Q` at `1.7`, smoothly downscaled on `1.0` monitors, no-op on
    `lapnix`) and publishes matching `Xft.dpi` in `RESOURCE_MANAGER` alongside
    XSETTINGS across lazy Xwayland restarts.
  - `modules/umbriel/output-actions-follow-seat-focus.patch` so directional and
    cyclic cross-output focus/move actions (`output-focus-*`,
    `column-move-to-output-*`, `window-move-to-output-*`,
    `workspace-move-to-output-*`, `workspace-swap-active-output-*`) resolve
    relative to the keyboard-focused window's output (falling back to the
    pointer output when nothing holds seat focus) instead of the mouse cursor.
- Compositor config lives in `dotfiles/umbriel/config.toml` (with scrolling
  layout, Niri-matching keybinds, and `hdr = "auto"` on `AW2725Q`).

## Deadband (`modules/deadband.nix`)

Packages [gamesir-linux-tools / Deadband](https://github.com/broroeror/gamesir-linux-tools)
(PySide6 + Qt6 + hidapi) with `libusb-1.0` patched to its Nix store path and
installs `70-gamesir.rules` and `70-deadband-g502x.rules` into
`services.udev.packages` for seat `uaccess` ACLs. Enable via
`programs.deadband.enable = true;`.

## Forged Alliance Forever (`modules/faf.nix`)

Provides `faf-install`, `faf`, `faf-shell`, and a desktop entry using a
`steam-run` FHS wrapper with extra libraries. Enable via
`programs.faf = { enable = true; directory = "faf-linux"; };`.

## Other modules

| Module | Purpose |
| :--- | :--- |
| `modules/disko-btrfs-luks.nix` | Single-disk GPT + LUKS2 + Btrfs subvolume layout, `zramSwap`, and monthly Btrfs scrub (see [install.md](install.md)). |
| `modules/docker.nix` | Enables Docker daemon and adds `finn` to the `docker` group. |
| `modules/lutris.nix` | Enables Lutris via Home Manager with UMU, Winetricks, Wine-Staging, Proton-GE, DW-Proton, and 32/64-bit GameMode and MangoHud support. |
| `modules/master-overrides.nix` | Optional helper to pull specific attribute paths from `inputs.nixpkgs-master` via an overlay. |
| `modules/netbird.nix` | Enables the NetBird client (`wt0`). |
| `modules/nvidia.nix` | Enables NVIDIA open kernel modules (`nvidiaPackages.latest`), modesetting, power management, and `nvidia-settings`. |
| `modules/r-lang.nix` | Installs `R` and `RStudio` wrapped with `tidyverse`, `rmarkdown`, `nycflights13`, and `palmerpenguins`. |
| `modules/steam.nix` | Enables Steam (with Proton-GE, DW-Proton, Remote Play, and local transfers), Gamescope, Gamemode, MangoHud, Protontricks, ProtonUp-Qt, and r2modman. |
| `modules/syncthing.nix` | Runs Syncthing as user `finn` with default sync/discovery ports open and installs `syncthingtray`. |
| `modules/virtualisation.nix` | Enables `libvirtd` (`qemu_kvm`, `swtpm`), `virt-manager`, SPICE USB redirection, `virt-viewer`, and `virbr0` DNS/DHCP firewall rules. |
