{
  description = "Whisp Overlay — a GTK4 dictation overlay for whisp-away";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    whisp-away.url = "github:madjinn/whisp-away";
  };

  outputs = { self, nixpkgs, whisp-away, ... }: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};

    python = pkgs.python3.withPackages (ps: [
      ps.pygobject3
      ps.numpy
      ps.sounddevice
    ]);

    whisp-overlay = pkgs.stdenv.mkDerivation {
      pname = "whisp-overlay";
      version = "0.1.0";
      src = ./.;

      nativeBuildInputs = [
        pkgs.wrapGAppsHook4
        pkgs.gobject-introspection
      ];

      buildInputs = [
        pkgs.gtk4
        pkgs.portaudio
        pkgs.glib
      ];

      installPhase = ''
        mkdir -p $out/bin $out/libexec
        cp overlay.py $out/libexec/whisp-overlay.py

        cat > $out/bin/whisp-overlay <<'WRAPPER'
        #!/bin/sh
        exec @python@ @out@/libexec/whisp-overlay.py "$@"
        WRAPPER
        chmod +x $out/bin/whisp-overlay

        substituteInPlace $out/bin/whisp-overlay \
          --replace-warn @python@ ${python}/bin/python3 \
          --replace-warn @out@ $out
      '';

      preFixup = ''
        gappsWrapperArgs+=(
          --prefix GI_TYPELIB_PATH : "${pkgs.gtk4}/lib/girepository-1.0"
          --set YDOTOOL_PATH "${pkgs.ydotool}/bin/ydotool"
          --set WL_COPY_PATH "${pkgs.wl-clipboard}/bin/wl-copy"
        )
      '';
    };

    whispAwayPkg = whisp-away.packages.${system}.default;

    whisp-away-launcher = pkgs.writeShellScriptBin "whisp-away-launcher" ''
      # Detect available VRAM (NVIDIA) or fall back to system RAM
      VRAM_MB=0
      if command -v nvidia-smi &>/dev/null; then
        VRAM_MB=$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d ' ')
      fi
      if [ "$VRAM_MB" -eq 0 ] 2>/dev/null; then
        VRAM_MB=$(${pkgs.gawk}/bin/awk '/MemAvailable/ {printf "%d", $2/1024}' /proc/meminfo)
      fi

      # Select best model that fits in available memory
      # Model VRAM requirements (approximate):
      #   large-v3:  ~3000 MB    medium.en: ~1500 MB
      #   small.en:  ~600 MB     base.en:   ~300 MB
      #   tiny.en:   ~200 MB
      if [ "$VRAM_MB" -ge 4000 ]; then
        MODEL="large-v3"
      elif [ "$VRAM_MB" -ge 2000 ]; then
        MODEL="medium.en"
      elif [ "$VRAM_MB" -ge 800 ]; then
        MODEL="small.en"
      elif [ "$VRAM_MB" -ge 400 ]; then
        MODEL="base.en"
      else
        MODEL="tiny.en"
      fi

      echo "Detected ''${VRAM_MB}MB available, selecting model: $MODEL"

      ${whispAwayPkg}/bin/download-whisper-model "$MODEL"

      exec ${whispAwayPkg}/bin/whisp-away daemon --backend whisper-cpp --model "$MODEL"
    '';

    dictate = pkgs.writeShellScriptBin "dictate" ''
      ${pkgs.glib}/bin/gdbus call --session \
        --dest=com.jboe.WhispOverlay \
        --object-path /com/jboe/WhispOverlay \
        --method org.freedesktop.Application.ActivateAction \
        toggle '[]' '{}'
    '';
  in {
    packages.${system} = {
      default = whisp-overlay;
      inherit whisp-overlay dictate whisp-away-launcher;
    };

    nixosModules.default = { pkgs, ... }: {
      users.users.jboe.packages = [
        dictate
        whispAwayPkg
      ];

      # ydotool daemon for simulating keypresses on GNOME Wayland
      systemd.user.services.ydotoold = {
        description = "ydotoold - ydotool daemon";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "${pkgs.ydotool}/bin/ydotoold";
          Restart = "on-failure";
        };
      };

      # WhispAway transcription daemon (Vulkan GPU-accelerated, model preloaded)
      systemd.user.services.whisp-away-daemon = {
        description = "WhispAway transcription daemon";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "${whisp-away-launcher}/bin/whisp-away-launcher";
          Restart = "on-failure";
          RestartSec = 3;
        };
        environment = {
          WA_WHISPER_SOCKET = "/tmp/whisp-away-daemon.sock";
        };
      };

      # Whisp Overlay (GTK4 waveform bar)
      systemd.user.services.whisp-overlay = {
        description = "Whisp Overlay (GTK4 dictation waveform)";
        wantedBy = [ "graphical-session.target" ];
        partOf = [ "graphical-session.target" ];
        after = [ "whisp-away-daemon.service" "ydotoold.service" "gnome-session-initialized.target" ];
        serviceConfig = {
          ExecStart = "${whisp-overlay}/bin/whisp-overlay";
          Restart = "always";
          RestartSec = 3;
        };
      };
    };
  };
}
