{ pkgs, ... }:
let
  ttsLauncher = pkgs.writeShellScript "qwen-tts-launch" ''
    set -euo pipefail
    base="''${TTS_STATE_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/tts}"
    mkdir -p "$base"
    exec 9>"$base/setup.lock"
    ${pkgs.util-linux}/bin/flock 9
    venv="$base/qwen-tts-venv"
    lock=${./speech-tts-requirements.lock}
    stamp="${pkgs.python312}:$lock"
    prev_stamp=""
    if [ -f "$base/requirements-path" ]; then
      prev_stamp="$(< "$base/requirements-path")"
    fi
    if [ ! -x "$venv/bin/python" ] || [ "$prev_stamp" != "$stamp" ]; then
      if [ ! -x "$venv/bin/python" ] || [ "''${prev_stamp%%:*}" != "${pkgs.python312}" ]; then
        ${pkgs.uv}/bin/uv venv --clear --python /usr/bin/python3.12 "$venv"
      fi
      ${pkgs.uv}/bin/uv pip sync --python "$venv/bin/python" --require-hashes "$lock"
      printf '%s\n' "$stamp" > "$base/requirements-path"
    fi
    ${pkgs.util-linux}/bin/flock -u 9
    exec "$venv/bin/python" ${./speech-tts.py} "$@"
  '';
  ttsRuntime = pkgs.buildFHSEnv {
    name = "qwen-tts";
    targetPkgs = p: [
      p.python312
      p.uv
      p.stdenv.cc.cc.lib
      p.zlib
      p.libsndfile
      p.sox
      p.cacert
    ];
    runScript = ttsLauncher;
    profile = ''
      export LD_LIBRARY_PATH=/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
      export UV_PYTHON_DOWNLOADS=never
      export PYTHONDONTWRITEBYTECODE=1
    '';
  };
  tts = pkgs.writeShellApplication {
    name = "tts";
    text = ''
      exec ${ttsRuntime}/bin/qwen-tts "$@"
    '';
  };
in
{
  assertions = [
    {
      assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
      message = "modules/speech-tts.nix requires x86_64-linux (pinned x86_64 wheel lock).";
    }
  ];

  environment.systemPackages = [ tts ];
}
