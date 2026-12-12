# my-rice

CachyOS Minimal setup with Niri, Ly, Amane and Suzuha, plus a wallpaper-derived palette shared by Niri and the Suzuha shell.

## Install

Run this from a normal user TTY account, not as root:

```bash
git clone https://github.com/shntsk/my-rice.git
cd my-rice
chmod +x install.sh
./install.sh
```

The installer requests sudo once and keeps the sudo ticket fresh while it runs.

It installs the CachyOS/Arch packages, Intel graphics stack (when Intel is detected), PipeWire, NetworkManager, Bluetooth, Ly, Niri, `paru`, Brave, Amane and Suzuha. It uses Amane's `dev` branch because Suzuha's per-application mixer needs the `AudioApp` API.

Existing configuration files replaced during an upgrade are moved into `~/.local/share/my-rice-backup/`. Existing Niri settings are preserved; the installer adds a theme include and only the missing startup commands.

## Wallpaper colours (Wallbash-style)

Suzuha stores the selected wallpaper in:

```
~/.local/state/amane/wallpaper-selection
```

A user systemd service watches that file. When it changes, the scripts in `scripts/`:

1. Extract a small palette from the selected image using ImageMagick.
2. Write the shared palette to `~/.local/state/amane/wallbash-palette`.
3. Regenerate `~/.config/niri/wallbash.kdl`.
4. Notify the running Amane shell to redraw.

The Niri theme disables the fixed blue focus ring, uses wallpaper-derived active and inactive border gradients, updates the Overview backdrop, and places Suzuha's wallpaper surface inside that backdrop. The Suzuha patch reads the same palette file, so both parts of the desktop use the same background, accent and light/dark choice.

Put your images in `~/Pictures/Wallpapers`. Suzuha's wallpaper picker can also select an image from another configured directory.

The generator is a small Wallbash-style implementation for this setup; it does not vendor the full 0xrinful dotfiles repository.

## Incremental updates

Run the same installer again after pulling this repository:

```bash
cd ~/my-rice
git pull --ff-only
./install.sh
```

Installed Pacman/AUR packages and fonts are checked before installing. The installer compares the embedded Amane library with the current Amane `dev` source, and fingerprints Suzuha's source, shaders, CAVA config and local patch. A README-only change does not trigger a rebuild. Amane or Suzuha are recompiled only when their relevant source fingerprint changes or the compiled shell is missing.

The `Validate rice installer` GitHub Actions workflow checks Bash/Python syntax and verifies that the Suzuha patch applies idempotently.

## Main paths

| Purpose | Path |
|---|---|
| Amane source | `~/src/amane` |
| Suzuha upstream source | `~/src/suzuha` |
| Patched Suzuha build config | `~/.config/amane` |
| Niri palette include | `~/.config/niri/wallbash.kdl` |
| Shared palette state | `~/.local/state/amane/wallbash-palette` |
| Wallpaper watcher | `my-rice-wallbash.service` |
