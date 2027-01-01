# my-rice

CachyOS Minimal setup with Niri, Ly, Amane, Suzuha, rsclip and SwayOSD. The desktop shell is written in Rust (Amane); no QML, Quickshell, Waybar or SDDM is required.

## Install

Run from a normal user TTY account, not as root:

```bash
git clone https://github.com/shntsk/my-rice.git
cd my-rice
chmod +x install.sh
./install.sh
```

The installer requests sudo once and refreshes the sudo ticket during the installation.

It installs the CachyOS/Arch packages, detected Intel graphics stack, PipeWire, SwayOSD, NetworkManager, Bluetooth, Ly, Niri, `paru`, rsclip v0.1.26 built from its upstream release tag, Helium, Amane and Suzuha. Amane is built from its `dev` branch because Suzuha's per-application mixer uses the newer `AudioApp` API.

Existing files replaced by the installer are backed up under `~/.local/share/my-rice-backup/`. The Niri migration replaces the root `binds {}` block with the managed keybind include and configures session startup, browser, KDE integration and touchpad taps.

## Helium

The installer reuses `helium` or `helium-browser` on PATH and installs `helium-browser-bin` with paru if neither exists. It sets Niri's `BROWSER` and `Mod+E` to the detected executable. When a Helium desktop entry is available, HTTP, HTTPS, HTML and XHTML open with Helium. Other browsers and their profiles are left in place.

## Application tray and touchpad

The installer adds an **Application tray** switch under **Super+, → Status bar**. It defaults to on. Apps that publish a StatusNotifierItem appear on the right. The older **System tray group** switch still controls the notification, network and Bluetooth shortcuts. Extra apps are accessible from the three-dot button.

| Mouse | Touchpad tap | Icon action |
|---|---|---|
| Left | One finger | Activate the app or open its primary menu |
| Right | Two fingers | Open the app menu |
| Middle | Three fingers | Secondary action, if supported |

Suzuha renders DBusMenu entries and submenus using the current palette. Escape or a click outside dismisses the menu. An app without a DBusMenu receives a native context menu request and decides how to handle it. Legacy XEmbed-only and passive items are not displayed.

Taps apply across Niri. The installer removes `off` and `disabled-on-external-mouse` from the main touchpad block, keeps scrolling and acceleration settings, and sets `tap-button-map "left-right-middle"`.

The user service `my-rice-tray.service` runs independently of Suzuha, joins an existing StatusNotifier watcher or provides its own, and caches icons under `$XDG_RUNTIME_DIR/my-rice-tray`. To check registration, run:

```bash
systemctl --user status my-rice-tray.service
busctl --user get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems
```

## Suzuha recovery

Log out of Niri and back in once after upgrading. Session init imports the current Wayland and Niri environment before starting `my-rice-suzuha.service`. The service runs the compiled shell directly so crashes reach the journal. It retries after two seconds, up to five starts in 30 seconds.

The bar can be covered during fullscreen. If it fails to return after leaving fullscreen or panels stop responding, press **Mod+Ctrl+Shift+R**. This resets the restart limit and restarts just Suzuha. Use this shortcut instead of `amane restart`, which would start a separate unmanaged process. Both fullscreen bindings ignore key repeats and have a 300 ms cooldown. Applications using their own fullscreen controls are unaffected.

To inspect a failure from the current boot, run:

```bash
journalctl --user -u my-rice-suzuha.service -b -n 80 --no-pager
```

## Keybindings

The navigation and window-management layout follows [0xrinful/dotfiles](https://github.com/0xrinful/dotfiles), with its external launcher, wallpaper, utility, power and mixer actions replaced by Suzuha IPC calls.

| Key | Action |
|---|---|
| `Mod+T` | Kitty terminal |
| `Mod+Q` | Close window |
| `Mod+E` | Helium |
| `Mod+F` | Maximize column (Niri default) |
| `Mod+N` | Thunar |
| `Mod+A` | Suzuha launcher |
| `Mod+Ctrl+Shift+R` | Restart Suzuha, even if its IPC is stuck |
| `Mod+V` | rsclip clipboard history (resident GTK4 overlay) |
| `Mod+Shift+W` | Suzuha wallpaper picker |
| `Mod+Shift+C` | Suzuha control center |
| `Mod+Ctrl+Alt+U` | Suzuha utilities |
| `Mod+Ctrl+Alt+L` | Lock screen |
| `Mod+Backspace` | Suzuha power menu |
| `Mod+Comma` | Suzuha settings |
| `Mod+M` | Suzuha audio mixer |
| `Mod+O` | Niri Overview |
| `Mod+H/J/K/L` | Focus columns/windows |
| `Mod+Shift+H/J/K/L` | Move columns/windows |
| `Mod+Alt+J/K` | Move window between workspaces |
| `Mod+Ctrl+J/K` | Move workspace |
| `Mod+1…9` | Focus workspace |
| `Mod+R` | Cycle column width |
| `Mod+Shift+R` | Cycle window height |
| `Mod+Ctrl+R` | Reset window height |
| `Mod+Shift+F` | Fullscreen window |
| `Alt+Return` | Fullscreen |
| `Mod+Minus/Equal` | Adjust column width |
| `Mod+Shift+Minus/Equal` | Adjust window height |
| `Mod+I` | Switch keyboard layout |
| `Print` | Screenshot screen |
| `Mod+P` | Screenshot |
| `Mod+Shift+P` | Color picker |
| `Mod+Escape` | Quit Niri |
| `Mod+F1` | Power off monitors |

The clipboard history uses [rsclip](https://github.com/jR4dh3y/rsclip), a Rust/GTK4 Wayland manager. The installer builds the pinned upstream tag `v0.1.26` into `~/.local/bin` instead of using the outdated `rsclip-bin` AUR release. `rsclipd.service` captures text, PNG images and file references into a SQLite database; `rsclip-ui.service` preloads the resident history overlay. `Mod+V` calls the matching `~/.local/bin/rsclipd toggle` command, which communicates with the resident UI without repeatedly starting GTK. The startup wrapper imports the current clipboard contents and keeps watching both the regular clipboard and the primary text selection. The overlay supports search, filters, previews, pins, OCR, links, colors and a separate masked Secrets view. Its dark graphite palette follows the wallpaper accent and Suzuha Light/Dark mode through Wallbash.

The installer disables the old `my-rice-cliphist.service`, removes its helper scripts and uninstalls the `cliphist` package. It also removes `rsclip-bin` when present, since that AUR package currently ships the older v0.1.11 CLI which lacks the `rsclipd toggle` and `rsclip preload` commands used by this integration. The previous cliphist cache is intentionally left untouched so its old history is not deleted. rsclip keeps its own SQLite history at `~/.local/state/rsclip/rsclip.db` and reads its settings from `~/.config/rsclip/config.toml`.

The rsclip configuration is installed at `~/.config/rsclip/config.toml`. Wallbash regenerates the included `themes/my-rice-wallbash.toml` whenever the wallpaper or Light/Dark mode changes; rsclip reloads the theme without restarting the daemon. Existing rsclip configuration files are preserved.

## Volume and brightness OSD

The dedicated XF86 audio and brightness keys use SwayOSD instead of creating desktop notifications. The resident `swayosd-server` keeps one layer-shell OSD on screen and updates its icon, percentage and progress bar as the value changes. Output volume is capped at 100%; microphone mute uses the same OSD.

The OSD stylesheet is generated from the current Wallbash accent and Light/Dark mode. Wallpaper or color-mode changes regenerate `~/.config/swayosd/style.css` and restart the server only when it is already running. The fallback stylesheet uses the active GTK theme colors until the first wallpaper palette is available. The installer preserves an existing SwayOSD config file and backs up an existing stylesheet before replacing it with the managed theme.

The Secrets view only masks values in the UI; rsclip stores secret values directly in its SQLite database without encryption. Do not use it as a password manager for sensitive credentials.

SwayOSD applies audio changes through the PulseAudio interface provided by PipeWire-Pulse and adjusts backlight levels through `brightnessctl`. The Amane IPC targets are documented in the [Suzuha README](https://github.com/MystiaFin/suzuha#ipc).

The managed keybindings live in `config/niri/keybinds.kdl` in this repository and are installed to `~/.config/niri/keybinds.kdl`.

## Window appearance

The installer loads `config/niri/window-rules.kdl` as a dedicated Niri include, based on the appearance rules in [0xrinful/dotfiles](https://github.com/0xrinful/dotfiles):

- `prefer-no-csd` asks supported applications not to draw their own client-side titlebars/decorations.
- Every window gets a 10 px corner radius with `clip-to-geometry true`, so its contents are clipped to the rounded shape.
- Kitty uses 85% opacity when unfocused and 95% when focused.
- Helium uses 95% opacity and disables drawing its border with the background.
- Thunar uses 90% opacity.

## Icons and file manager sizing

The icon theme follows the reference rice: `Tela-circle-dracula` is applied to GTK 3, GTK 4/libadwaita and Qt 6 through qt6ct. The installer preserves the selected Wallbash GTK color theme while changing only the icon theme.

Thunar's icon view is reduced from its 100% default to 50%, and its sidebar/tree icons are set to 16 px. Toolbar icons use GTK's small-toolbar size. The Niri environment selects qt6ct so Qt applications use the same icon theme.

Opacity and titlebar behavior depend on each application's Wayland support. Applications that ignore the no-CSD preference may still draw their own decorations.

## Wallpaper collection

The installer clones [MystiaFin/Wallpapers](https://github.com/MystiaFin/Wallpapers) into:

```
~/Pictures/Wallpapers/MystiaFin
```

Suzuha's **Settings → Wallpaper** folder is set to this collection on first installation. The picker can also be pointed at another folder in Suzuha settings.

## Wallpaper-derived Niri colors and Auto/Light/Dark

The shared theme uses a Wallbash-style palette derived from the selected Suzuha wallpaper.

- Suzuha stores the selected image at `~/.local/state/amane/wallpaper-selection`.
- Suzuha stores color and integration settings at `~/.local/state/amane/settings`.
- A user service watches both files.
- The watcher generates `~/.local/state/amane/wallbash-palette` and `~/.config/niri/wallbash.kdl`.
- Niri receives wallpaper-based active/inactive border gradients and an Overview backdrop; its fixed blue focus ring is disabled.
- The local Suzuha patch reads the same palette, so the shell and Niri share the wallpaper background, accent and light/dark mode.

Choose the mode from **Suzuha → Settings → Colors → Color mode**:

- **Auto** follows the wallpaper brightness.
- **Light** forces the light palette.
- **Dark** forces the dark palette.

The installer preserves this choice on subsequent runs. When you change the setting, the watcher regenerates the Niri theme and reloads Niri.

### Applications

On the first managed installation, GTK and terminal integrations are enabled in Suzuha settings:

- **GTK 3/4 and libadwaita:** Suzuha generates corresponding light and dark GTK themes, updates the desktop `color-scheme` preference through dconf, and refreshes the GTK 4 stylesheet link.
- **Kitty:** Suzuha writes its generated palette to `~/.local/state/amane/terminal-colors-kitty.conf`; the installed Kitty config includes that file and allows Amane to recolor running Kitty windows.
- **KDE/Qt applications (including Kate):** the installer adds `plasma-integration` and selects the KDE Qt platform theme (`QT_QPA_PLATFORMTHEME=kde`) instead of forcing qt6ct. Wallbash generates a `MyRice-Wallbash.colors` KColorScheme from the selected wallpaper and writes the active scheme, wallpaper-derived accent and Tela icon theme to `~/.config/kdeglobals`. Kate and other KDE apps read these settings through KColorScheme. Restart an already-open Qt application to reload its palette.
  Kate's editor syntax-highlighting theme remains independently selectable in Kate; this integration changes the application interface palette and accent without overwriting your chosen code-highlighting colors.
- **Telegram Desktop:** the same Qt/KDE platform integration and system `prefer-dark` / `prefer-light` hint provide the best available system-theme integration. Telegram's custom chat theme may still need **Settings → Chat Settings → Auto-Night Mode → Follow System**; Telegram can retain its own chat colors independently of the window palette.

Other integrations (tmux, Neovim, Vesktop, Spotify, btop and Cava) remain opt-in under **Suzuha → Settings → Integrations**. Not every application honors the desktop color-scheme preference; the exact behavior depends on the application.

## Incremental updates

Run the same installer again after pulling this repository:

```bash
cd ~/my-rice
git pull --ff-only
bash install.sh
```

Pacman packages, AUR packages and fonts are checked before installation. The Amane CLI check compares the embedded library with the current Amane `dev` source. Suzuha's build fingerprint tracks its Rust source, shaders, CAVA config, Amane library hash and local patch version. Documentation-only changes do not trigger a rebuild; Amane or Suzuha are rebuilt only when their relevant source changes or the compiled shell is missing.

The GitHub Actions workflow checks Bash/Python syntax, Niri config migration, patch idempotence and compilation of the patched Suzuha against Amane `dev`.

## Main paths

| Purpose | Path |
|---|---|
| Amane source | `~/src/amane` |
| Suzuha upstream source | `~/src/suzuha` |
| Patched Suzuha build config | `~/.config/amane` |
| Niri main config | `~/.config/niri/config.kdl` |
| Managed keybindings | `~/.config/niri/keybinds.kdl` |
| Niri wallpaper palette include | `~/.config/niri/wallbash.kdl` |
| Shared palette state | `~/.local/state/amane/wallbash-palette` |
| Suzuha wallpaper selection | `~/.local/state/amane/wallpaper-selection` |
| Wallpapers | `~/Pictures/Wallpapers/MystiaFin` |
| Suzuha shell | `my-rice-suzuha.service` |
| Wallpaper watcher | `my-rice-wallbash.service` |
| Clipboard daemon | `rsclipd.service` |
| Clipboard overlay preloader | `rsclip-ui.service` |
| Clipboard database | `~/.local/state/rsclip/rsclip.db` |
| Clipboard config | `~/.config/rsclip/config.toml` |
| rsclip binaries | `~/.local/bin/rsclip` and `~/.local/bin/rsclipd` |
| Volume/brightness OSD | `swayosd.service` |
| SwayOSD stylesheet | `~/.config/swayosd/style.css` |
| Wallbash OSD theme sync | `~/.local/bin/wallbash-swayosd-sync.sh` |
