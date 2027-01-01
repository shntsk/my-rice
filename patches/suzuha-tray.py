"""Install the native tray module in the staged Suzuha tree, never in the checkout."""
from pathlib import Path
import shutil
import sys

root = Path(sys.argv[1]) / "src"


def replace(path, old, new):
    file = root / path
    text = file.read_text()
    if new in text:
        return
    if text.count(old) != 1:
        raise SystemExit(f"Suzuha {path} changed, cannot safely install the application tray")
    file.write_text(text.replace(old, new, 1))


shutil.copyfile(Path(__file__).with_name("app_tray.rs"), root / "app_tray.rs")
replace("main.rs", "mod app_icon;", "mod app_icon;\nmod app_tray;")
replace("main.rs", ".window_per_monitor(bar::view)",
        ".window_per_monitor(bar::view)\n        .window_per_monitor(app_tray::menu)")
replace("bar.rs", "system::view(&theme, third)", "system::view(monitor, &theme, third)")
replace("bar/system.rs", "pub fn view(theme: &Theme, width: f32)",
        "pub fn view(monitor: &amane::Monitor, theme: &Theme, width: f32)")
replace("bar/system.rs", '    if settings.flag("bar_battery") {', '''    if settings.flag("bar_app_tray") {
        let mut room = width - 40.0;
        if settings.flag("bar_tray") { room -= TRAY_WIDTH + 10.0; }
        if settings.flag("bar_memory") { room -= 94.0; }
        if settings.flag("bar_battery") && Battery::read().present() { room -= 88.0; }
        if recorder::status().is_some() { room -= 98.0; }
        if let Some(strip) = crate::app_tray::strip(monitor, theme, room) {
            items.push(Box::new(strip));
        }
    }

    if settings.flag("bar_battery") {''')
replace("settings/store.rs", 'const DEFAULTS: [(&str, &str); 72]', 'const DEFAULTS: [(&str, &str); 73]')
replace("settings/store.rs", '    ("bar_tray", "true"),',
        '    ("bar_tray", "true"),\n    ("bar_app_tray", "true"),')
replace("settings/pages/bar.rs", '    switch::add(page, "bar_memory", "Memory", "Show memory usage");',
        '''    switch::add(page, "bar_memory", "Memory", "Show memory usage");
    switch::add(page, "bar_app_tray", "Application tray", "Show background apps and their menus");''')
