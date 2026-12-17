[< back to readme](readme.md)

# Flake inputs
- [nixos-unstable](https://github.com/NixOS/nixpkgs/tree/nixos-unstable)
- [nixpkgs-master](https://github.com/NixOS/nixpkgs/tree/master) *(optional override source for `modules/master-overrides.nix`)*
- [home-manager](https://github.com/nix-community/home-manager)
- [sops-nix](https://github.com/Mic92/sops-nix)
- [disko](https://github.com/nix-community/disko)
- [hermes-agent](https://github.com/NousResearch/hermes-agent)

# Non-Flake inputs
## dotfiles/
- [bash/bashrc.git_prompt](https://github.com/jktr/dotfiles/blob/ea53b1f984de0d226f2cb57945cf5fd69c5c1642/zsh/zshrc.d/50-prompt.sh#L93)
- [nvim/](https://github.com/tonybanters/nvim)
- mpv/
  - [uosc](https://github.com/tomasklaen/uosc)
  - [thumbfast](https://github.com/po5/thumbfast/tree/master)

## Pinned packages in `modules/` and `home.nix`
- [bar-lobby](https://github.com/beyond-all-reason/bar-lobby) (`modules/bar-native/package.nix`)
- [gamesir-linux-tools / Deadband](https://github.com/broroeror/gamesir-linux-tools) (`modules/deadband/package.nix`)
- [FAForever/faf-linux](https://github.com/FAForever/faf-linux) (`modules/faf.nix`)
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (`modules/speech-cuda-runtime.nix`)
- [sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8](https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8) (`modules/speech-transcription.nix`)
- [kanji-colorize](https://github.com/cayennes/kanji-colorize) & [KanjiVG](https://github.com/KanjiVG/kanjivg) (`home.nix`)
