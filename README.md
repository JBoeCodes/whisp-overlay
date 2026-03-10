# Whisp Overlay

A GTK4 dictation overlay for [whisp-away](https://github.com/madjinn/whisp-away) on Linux.

Whisp Overlay provides a visual waveform bar that appears while you dictate, sends your audio to a running [whisp-away](https://github.com/madjinn/whisp-away) daemon for transcription, and types the result at your cursor. It's designed for GNOME on Wayland but should work with any compositor that supports GTK4.

**All speech recognition is performed by [whisp-away](https://github.com/madjinn/whisp-away)** by [Martin Thoren](https://github.com/madjinn). Whisp Overlay is just a GUI frontend — it does not perform any transcription itself.

## How it works

1. Press a keybinding to toggle dictation (via D-Bus)
2. A small overlay window appears with an animated waveform
3. Press the keybinding again to stop recording
4. Audio is sent to the whisp-away daemon over a Unix socket
5. Transcribed text is typed at your cursor via ydotool

## Requirements

- [whisp-away](https://github.com/madjinn/whisp-away) daemon running
- GTK4
- ydotool (for typing text on Wayland)
- wl-clipboard (for clipboard fallback)
- PipeWire or PulseAudio (for audio capture)

## Installation (NixOS)

Add whisp-overlay as a flake input and import its NixOS module:

```nix
# flake.nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    whisp-overlay.url = "github:JBoeCodes/whisp-overlay";
  };

  outputs = { nixpkgs, whisp-overlay, ... }: {
    nixosConfigurations.yourhostname = nixpkgs.lib.nixosSystem {
      modules = [
        whisp-overlay.nixosModules.default
        # ... your other modules
      ];
    };
  };
}
```

The NixOS module sets up:
- **whisp-away daemon** — auto-selects the best Whisper model for your GPU/RAM
- **whisp-overlay service** — the GTK4 overlay
- **ydotoold service** — for typing transcribed text on Wayland
- **`dictate` command** — toggle recording via D-Bus

## Usage

Trigger dictation with the `dictate` command, or bind it to a keyboard shortcut:

```bash
dictate  # toggle recording on/off
```

## Known Issues

- **Evaluation warning during build**: You may see a warning like `evaluation warning: No output hash provided for git+https://codeberg.org/madjinn/whisper-rs.git?branch=whisp-away#...` during `nixos-rebuild`. This is harmless and comes from upstream [whisp-away](https://github.com/madjinn/whisp-away) — its cargo vendoring fetches a git dependency without a `narHash`. It does not affect the build.

## Acknowledgments

This project is a GUI frontend for **[whisp-away](https://github.com/madjinn/whisp-away)** by **[Martin Thoren](https://github.com/madjinn)**, which does all the heavy lifting — local speech recognition powered by OpenAI Whisper models with GPU acceleration. whisp-away is licensed under the [MIT License](https://github.com/madjinn/whisp-away/blob/main/LICENSE).

## License

[MIT](LICENSE)
