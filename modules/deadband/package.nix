{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  python3,
  qt6,
  libusb1,
}:

let
  pythonEnv = python3.withPackages (ps: [
    ps.pyside6
    ps.hidapi
  ]);
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "deadband";
  version = "0.8.0";

  src = fetchFromGitHub {
    owner = "broroeror";
    repo = "gamesir-linux-tools";
    tag = "v${finalAttrs.version}";
    hash = "sha256-opDf9u0fQFDlHt7IWFfsuhkaiBpNjehR/STjbsijpWc=";
  };

  nativeBuildInputs = [
    makeWrapper
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtmultimedia
    qt6.qtsvg
    qt6.qtwayland
  ];

  dontWrapQtApps = true;

  postPatch = ''
    substituteInPlace vendors/gamesir/usb_transport.py \
      --replace-fail "ctypes.util.find_library('usb-1.0')" "'${lib.getLib libusb1}/lib/libusb-1.0.so.0'"
  '';

  installPhase = ''
    runHook preInstall

    local share="$out/share/deadband"
    install -d "$share" "$share/assets" "$share/hid-bpf"
    install -Dm644 ./*.py "$share"/
    rm -f "$share/smoke_test.py" "$share"/*_test.py "$share"/*_tests.py

    cp -r vendors qml translations "$share"/
    find "$share/vendors" -name '__pycache__' -type d -prune -exec rm -rf {} +

    install -Dm644 -t "$share/hid-bpf" packaging/hid-bpf/*.bpf.o
    install -Dm644 \
      assets/icon.png \
      assets/icon-64.png \
      assets/icon-48.png \
      assets/glyph-pad.png \
      assets/glyph-pad-dark.png \
      "$share/assets/"

    # Keep copies of the udev rules beside deadband.py for --doctor and install
    # them into lib/udev/rules.d so services.udev.packages picks them up with
    # the 70- prefix (sorting before 73-seat-late.rules for uaccess ACLs).
    install -Dm644 70-gamesir.rules "$share/70-gamesir.rules"
    install -Dm644 70-gamesir.rules "$out/lib/udev/rules.d/70-gamesir.rules"
    install -Dm644 packaging/udev/70-deadband-g502x.rules \
      "$share/packaging/udev/70-deadband-g502x.rules"
    install -Dm644 packaging/udev/70-deadband-g502x.rules \
      "$out/lib/udev/rules.d/70-deadband-g502x.rules"

    install -Dm644 packaging/deadband.desktop \
      "$out/share/applications/deadband.desktop"

    for sz in 48 64 128; do
      install -Dm644 "assets/icon-''${sz}.png" \
        "$out/share/icons/hicolor/''${sz}x''${sz}/apps/deadband.png"
    done
    install -Dm644 assets/icon.png \
      "$out/share/icons/hicolor/256x256/apps/deadband.png"

    install -Dm644 completions/bash/deadband \
      "$out/share/bash-completion/completions/deadband"
    install -Dm644 completions/zsh/_deadband \
      "$out/share/zsh/site-functions/_deadband"
    install -Dm644 completions/fish/deadband.fish \
      "$out/share/fish/vendor_completions.d/deadband.fish"

    install -Dm644 LICENSE "$out/share/licenses/deadband/LICENSE"

    runHook postInstall
  '';

  postFixup = ''
    makeWrapper "${pythonEnv}/bin/python3" "$out/bin/deadband" \
      --add-flags "$out/share/deadband/deadband.py" \
      --set QT_QUICK_CONTROLS_STYLE Basic \
      --set LC_NUMERIC C \
      "''${qtWrapperArgs[@]}"
  '';

  meta = {
    description = "Linux configuration app for GameSir controllers and Logitech mice";
    homepage = "https://github.com/broroeror/gamesir-linux-tools";
    license = lib.licenses.mit;
    mainProgram = "deadband";
    platforms = lib.platforms.linux;
  };
})
