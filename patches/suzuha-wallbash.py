#!/usr/bin/env python3
"""Patch the local Suzuha checkout to consume Wallbash's shared palette."""

from pathlib import Path
import sys

if len(sys.argv) != 2:
    raise SystemExit("usage: suzuha-wallbash.py SUZUHA_CONFIG_DIR")

root = Path(sys.argv[1])
theme_path = root / "src/theme.rs"
main_path = root / "src/main.rs"

if not theme_path.is_file() or not main_path.is_file():
    raise SystemExit(f"Not a Suzuha source tree: {root}")

theme = theme_path.read_text()
marker = "// MY-RICE WALLBASH PALETTE INTEGRATION"

if marker not in theme:
    imports_old = "use amane::{Color, Palette, Service};"
    imports_new = "use std::{env, fs};\n\nuse amane::{Color, Palette, Service};"
    if imports_old not in theme:
        raise SystemExit("Suzuha theme.rs changed: cannot locate Amane imports safely.")
    theme = theme.replace(imports_old, imports_new, 1)

    anchor = "pub use mode::Mode;"
    helper = r'''
pub use mode::Mode;

// MY-RICE WALLBASH PALETTE INTEGRATION
// The watcher writes this file whenever Suzuha changes its wallpaper.
struct WallbashPalette {
    light: bool,
    background: Color,
    accent: Color,
}

fn wallbash_palette() -> Option<WallbashPalette> {
    let home = env::var("HOME").ok()?;
    let path = format!("{home}/.local/state/amane/wallbash-palette");
    let contents = fs::read_to_string(path).ok()?;

    let mut light = None;
    let mut background = None;
    let mut accent = None;

    for line in contents.lines() {
        let Some((key, value)) = line.split_once('=') else {
            continue;
        };

        match key.trim() {
            "mode" => {
                light = match value.trim() {
                    "light" => Some(true),
                    "dark" => Some(false),
                    _ => None,
                };
            }
            "background" => background = parse_wallbash_color(value),
            "accent" => accent = parse_wallbash_color(value),
            _ => {}
        }
    }

    Some(WallbashPalette {
        light: light?,
        background: background?,
        accent: accent?,
    })
}

fn parse_wallbash_color(value: &str) -> Option<Color> {
    let hex = value.trim().trim_matches('"').strip_prefix('#')?;
    if hex.len() != 6 || !hex.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return None;
    }

    let red = u8::from_str_radix(&hex[0..2], 16).ok()?;
    let green = u8::from_str_radix(&hex[2..4], 16).ok()?;
    let blue = u8::from_str_radix(&hex[4..6], 16).ok()?;

    Some(Color::rgb(red, green, blue))
}
'''
    if anchor not in theme:
        raise SystemExit("Suzuha theme.rs changed: cannot locate Mode export safely.")
    theme = theme.replace(anchor, helper.strip("\n"), 1)

    old_palette = '''    drop(settings);

    let palette = Palette::read();

    // a choice made by hand wins, otherwise a bright wallpaper gets a light theme
    let light = forced.unwrap_or(palette.light());

    let base = palette.background();
    let seed = manual_accent.unwrap_or(palette.accent());'''
    new_palette = '''    let follow_wallpaper = settings.flag("follow_wallpaper");
    drop(settings);

    let palette = Palette::read();
    let wallbash = if follow_wallpaper { wallbash_palette() } else { None };

    // Prefer the shared Wallbash palette when following the wallpaper.
    let light = forced.unwrap_or_else(|| {
        wallbash.as_ref().map_or_else(|| palette.light(), |colors| colors.light)
    });

    let base = wallbash
        .as_ref()
        .map_or_else(|| palette.background(), |colors| colors.background);
    let seed = manual_accent.unwrap_or_else(|| {
        wallbash.as_ref().map_or_else(|| palette.accent(), |colors| colors.accent)
    });'''
    if old_palette not in theme:
        raise SystemExit("Suzuha theme.rs changed: cannot locate dynamic palette block safely.")
    theme = theme.replace(old_palette, new_palette, 1)
    theme_path.write_text(theme)

main = main_path.read_text()

# Expose Suzuha's built-in power panel through Amane IPC for the reference keybind.
power_marker = "fn my_rice_power_ipc(arguments: &[String]) -> String {"
if power_marker not in main:
    main_anchor = "fn main() {"
    power_handler = """fn my_rice_power_ipc(arguments: &[String]) -> String {
    let command = arguments.first().map(String::as_str).unwrap_or("toggle");
    let shown = overlay::Overlay::read().power_menu.shown;
    let wanted = match command {
        "show" => true,
        "hide" => false,
        _ => !shown,
    };

    if wanted != shown {
        overlay::Overlay::toggle_power_menu();
    }

    String::from("ok")
}

"""
    if main_anchor not in main:
        raise SystemExit("Suzuha main.rs changed: cannot locate main() for power IPC.")
    main = main.replace(main_anchor, power_handler + main_anchor, 1)

if '.ipc("power", my_rice_power_ipc)' not in main:
    run_anchor = "        .run();"
    if run_anchor not in main:
        raise SystemExit("Suzuha main.rs changed: cannot locate App::run() for power IPC.")
    main = main.replace(
        run_anchor,
        '        .ipc("power", my_rice_power_ipc)\n' + run_anchor,
        1,
    )

handler_marker = "fn wallbash_updated(_: &[String]) -> String {"
if handler_marker not in main:
    main_anchor = "fn main() {"
    if main_anchor not in main:
        raise SystemExit("Suzuha main.rs changed: cannot locate main().")
    main = main.replace(
        main_anchor,
        'fn wallbash_updated(_: &[String]) -> String {\n    String::from("ok")\n}\n\n' + main_anchor,
        1,
    )

if '.ipc("wallbash", wallbash_updated)' not in main:
    run_anchor = "        .run();"
    if run_anchor not in main:
        raise SystemExit("Suzuha main.rs changed: cannot locate App::run().")
    main = main.replace(
        run_anchor,
        '        .ipc("wallbash", wallbash_updated)\n' + run_anchor,
        1,
    )

main_path.write_text(main)
print("Suzuha patched for shared Wallbash colors.")
