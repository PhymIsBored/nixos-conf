{ inputs, pkgs, ... }:
let
  # Evaluate sherpa-onnx from a cudaSupport-enabled nixpkgs instance so it hits
  # cache.nixos-cuda.org (a per-package .override misses the binary cache).
  #
  # TEMPORARY WORKAROUND: nixos-unstable onnxruntime-1.32.0 fails CUDA builds
  # (sm_107 FP4 error, missing nvtx, missing removeReferencesTo, and nested
  # CMake CUDA probe — fixed on nixpkgs master in NixOS/nixpkgs#608174), so it
  # is also missing from cache.nixos-cuda.org. Pin to desknix's RTX 5070 Ti
  # (sm_120), backport the missing build deps/flags from #608174, and drop
  # unused providers/bindings so the local fallback build succeeds and finishes
  # quickly.
  # To remove once https://hydra.nixos-cuda.org/job/nixos-cuda/cuda-packages-unstable/sherpa-onnx.x86_64-linux
  # succeeds again: delete `cudaCapabilities` below and change `cudaRuntime`
  # back to `pkgsCuda.sherpa-onnx`.
  pkgsCuda = import inputs.nixpkgs {
    system = pkgs.stdenv.hostPlatform.system;
    config = {
      allowUnfree = true;
      cudaSupport = true;
      cudaCapabilities = [ "12.0" ]; # TEMPORARY (see comment above)
    };
  };
  cudaRuntime = pkgsCuda.sherpa-onnx.override {
    onnxruntime =
      (pkgsCuda.onnxruntime.override {
        pythonSupport = false;
        ncclSupport = false;
        tensorrtSupport = false;
        openvinoSupport = false;
      }).overrideAttrs
        (old: {
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
            pkgsCuda.removeReferencesTo
          ];
          buildInputs = (old.buildInputs or [ ]) ++ [
            pkgsCuda.cudaPackages.nvtx
          ];
          cmakeFlags = (old.cmakeFlags or [ ]) ++ [
            (pkgsCuda.lib.cmakeFeature "CMAKE_CUDA_COMPILER" (
              pkgsCuda.lib.getExe pkgsCuda.cudaPackages.cuda_nvcc
            ))
          ];
        });
    pythonSupport = false;
    websocketSupport = false;
  };
  # Pin the official Hugging Face mirror by commit rather than GitHub's mutable
  # `asr-models` release tag (whose tarball is overwritten in place). Symlinking
  # via linkFarm also keeps the fixed-output files live across stdenv rebuilds
  # and GC without storing a duplicate compressed tarball.
  parakeetRev = "47ae16ffe8296c615b38407145d645adf5f9e8c0";
  parakeetModel = pkgs.linkFarm "parakeet-tdt-0.6b-v3-int8" (
    builtins.mapAttrs
      (
        name: hash:
        pkgs.fetchurl {
          url = "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/${parakeetRev}/${name}";
          inherit hash;
        }
      )
      {
        "encoder.int8.onnx" = "sha256-Jpw4GbMzlcmoW2ivpjeNdstSzLLzjLnmVyhcI+Ch6+g=";
        "decoder.int8.onnx" = "sha256-AiKoYUcpnU3ukO35W20Tgn7bQq2LfJzwslgvAwk3wLU=";
        "joiner.int8.onnx" = "sha256-y9AvNpbplElwER+0OdnD/TZagDdFZfE/K5xwB9JT/Jg=";
        "tokens.txt" = "sha256-1YVEZ56kvGrFY9H1Ret9R0vWz6Rn8KbiwdwcfTfjw10=";
      }
  );
  qwenLauncher = pkgs.writeShellScript "qwen-transcription-launch" ''
    set -euo pipefail
    base="''${TRANSCRIBE_STATE_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/transcription}"
    mkdir -p "$base"
    exec 9>"$base/setup.lock"
    ${pkgs.util-linux}/bin/flock 9
    venv="$base/qwen-venv"
    lock=${./speech-requirements.lock}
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
    exec "$venv/bin/python" ${./speech-transcribe.py} "$@"
  '';
  qwenRuntime = pkgs.buildFHSEnv {
    name = "qwen-transcription";
    targetPkgs = p: [
      p.python312
      p.uv
      p.stdenv.cc.cc.lib
      p.zlib
      p.libsndfile
      p.sox
      p.ffmpeg
      p.cacert
    ];
    runScript = qwenLauncher;
    profile = ''
      export LD_LIBRARY_PATH=/run/opengl-driver/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
      export UV_PYTHON_DOWNLOADS=never
      export PYTHONDONTWRITEBYTECODE=1
    '';
  };
  transcribe = pkgs.writeShellApplication {
    name = "transcribe";
    runtimeInputs = [
      pkgs.python3
      pkgs.ffmpeg
    ];
    text = ''
      mode=""
      want_help=0
      skip_next=0
      end_of_opts=0
      for arg in "$@"; do
        if [ "$skip_next" -eq 1 ]; then
          skip_next=0
          continue
        fi
        if [ "$end_of_opts" -eq 0 ]; then
          case "$arg" in
            -h | --help)
              want_help=1
              break
              ;;
            --)
              end_of_opts=1
              continue
              ;;
            --language | --format | --device | --output | --chunk-seconds | --limit-seconds)
              skip_next=1
              continue
              ;;
            --language=* | --format=* | --device=* | --output=* | --chunk-seconds=* | --limit-seconds=* | -*)
              continue
              ;;
          esac
        fi
        if [ -z "$mode" ]; then
          mode="$arg"
        fi
      done

      if [ "$want_help" -eq 1 ]; then
        exec ${pkgs.python3}/bin/python3 ${./speech-transcribe.py} "$@"
      fi

      case "$mode" in
        accuracy)
          exec ${qwenRuntime}/bin/qwen-transcription "$@"
          ;;
        *)
          export PARAKEET_MODEL=${parakeetModel}
          export SHERPA_CUDA_BIN=${cudaRuntime}/bin/sherpa-onnx-offline
          exec ${pkgs.python3}/bin/python3 ${./speech-transcribe.py} "$@"
          ;;
      esac
    '';
  };
in
{
  assertions = [
    {
      assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
      message = "modules/speech-transcription.nix requires x86_64-linux (pinned x86_64 wheel lock).";
    }
  ];

  environment.systemPackages = [ transcribe ];
}
