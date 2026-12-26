# RipDisc

Cross-platform (**Linux & Windows**) Electron desktop app for ripping **DVD, Blu-Ray, and 4K UHD** discs straight to your Movies & TV library using MakeMKV and HandBrakeCLI.

## Features
- **Guided Wizard UI**: Movie & TV Show flows with live optical drive detection, smart disc title suggestions, auto episode numbering, and duration filtering.
- **Full 4K UHD Support**: True 2160p 10-bit HDR10 H.265 encoding with lossless surround audio passthrough (`TrueHD / Atmos`, `DTS-HD MA`, `AC3`, `EAC3`, `DTS`, `AAC`) or **Lossless 4K Remux** mode.
- **Auto Hardware Acceleration**: Automatically detects **NVIDIA NVENC**, **Intel Quick Sync**, or **AMD VCE / VA-API** with automatic CPU fallback (`x265_10bit` / `x264`).
- **Track Selection**: Default one-click **Rip All Tracks** or optional **Select Tracks** scan to pick exact titles before ripping.
- **Built-in Utilities**: One-click MakeMKV beta key fetch/save, tool status & installer, failed-transfer retry, temp file cleanup, desktop notifications, and optional looping menu music (`music/ripdisc.mp3`).

## Running RipDisc

### Linux
Run directly or install `RipDisc.desktop` into `~/.local/share/applications/`:
```bash
./launch-linux.sh
```
*(First run caches Electron locally in `~/.local/share/ripdisc-gui` so `node_modules` stays off network shares.)*

### Windows
Double-click `launch-windows.bat` (requires Node.js LTS, MakeMKV, and HandBrakeCLI).
*(First run caches Electron locally in `%LOCALAPPDATA%\RipDiscGUI`.)*

### Optional Menu Music
Drop `ripdisc.mp3` (`.ogg`, `.wav`, `.m4a`, or `.flac`) into `music/` (shared across machines) or your local config folder (`~/.config/ripdisc/music/` on Linux, `%APPDATA%\RipDisc\music\` on Windows).

## CLI & Legacy Scripts
- `cli/` — Terminal scripts (`RipDiscLinux.sh`, `RipDisc.ps1`, `RipDisc-CLI.desktop`)
- `legacy/` — Older PowerShell scripts
