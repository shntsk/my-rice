// The watcher lives independently of Suzuha. All D-Bus calls run off the render thread.
use std::thread;
use amane::{
    Argument, Bus, Button, Center, Column, End, Full, Image, Key, Keyboard, Layer,
    LayerWindow, Monitor, Padding, Parent, Pointer, Rectangle, Row, ScrollArea,
    Service, Start, Text, Value, Widget, Zone,
};
use crate::{bar, fonts, settings::Settings, theme::{self, Theme}};

const API: &str = "org.myrice.Tray";
const PATH: &str = "/org/myrice/Tray";
const SLOT: f32 = 26.0;

#[derive(Clone)]
struct Item {
    key: String,
    icon: String,
    title: String,
}

#[derive(Clone)]
enum Action {
    App(Item),
    Page(String, Vec<i32>),
    Select(String, i32),
    None,
}

struct Entry {
    label: String,
    action: Action,
}

#[derive(Default)]
struct Tray {
    items: Vec<Item>,
    monitor: String,
    menu: Vec<Entry>,
    hover: Option<usize>,
    generation: u64,
}

impl Service for Tray {
    fn new() -> Self { Self::default() }

    fn listen() {
        let updates = Bus::session().signals(API, "Changed");
        refresh();
        for _ in updates {
            refresh();
        }
    }
}

fn call(method: &str, args: &[Argument]) -> Value {
    Bus::session().call(API, PATH, API, method, args)
}

fn refresh() {
    let reply = call("List", &[]);
    let items: Vec<Item> = reply.list().iter().filter_map(|row| {
        let [id, icon, title] = row.list() else { return None };
        Some(Item {
            key: id.text().into(),
            icon: icon.text().into(),
            title: title.text().into(),
        })
    }).collect();
    let mut tray = Tray::write();
    if !tray.items.iter().map(|i| &i.key).eq(items.iter().map(|i| &i.key)) {
        tray.generation += 1;
        tray.menu.clear();
        tray.hover = None;
    }
    tray.items = items;
}

fn close() {
    let mut tray = Tray::write();
    tray.generation += 1;
    tray.menu.clear();
    tray.hover = None;
}

fn open(key: String, button: Button, parents: Vec<i32>, monitor: String) {
    let generation = {
        let mut tray = Tray::write();
        tray.generation += 1;
        tray.generation
    };
    thread::spawn(move || {
        let action = match button {
            Button::Left => "left",
            Button::Middle => "middle",
            Button::Right => "right",
        };
        let parent = parents.last().copied().unwrap_or(0);
        let reply = call("Open", &[key.as_str().into(), action.into(), parent.into()]);
        let mut menu = Vec::new();
        if parents.len() > 1 {
            let mut previous = parents.clone();
            previous.pop();
            menu.push(Entry { label: "‹  Back".into(), action: Action::Page(key.clone(), previous) });
        }
        for row in reply.list() {
            let [number, label, enabled, branch] = row.list() else { continue };
            let id = number.number() as i32;
            let mut label = label.text().to_owned();
            let action = if !enabled.bool() {
                Action::None
            } else if branch.bool() {
                let mut next = parents.clone();
                next.push(id);
                label.push_str("   ›");
                Action::Page(key.clone(), next)
            } else {
                Action::Select(key.clone(), id)
            };
            menu.push(Entry { label, action });
        }
        let mut tray = Tray::write();
        if generation == tray.generation {
            tray.monitor = monitor;
            tray.menu = menu;
            tray.hover = None;
        }
    });
}

fn activate(action: Action, button: Button, monitor: String) {
    match action {
        Action::App(item) => {
            close();
            open(item.key, button, vec![0], monitor);
        }
        Action::Page(key, parents) => open(key, Button::Right, parents, monitor),
        Action::Select(key, id) => {
            close();
            thread::spawn(move || { call("Select", &[key.as_str().into(), id.into()]); });
        }
        Action::None => {}
    }
}

fn image(item: &Item, theme: &Theme) -> Rectangle {
    let slot = Rectangle::new().width(17.0).height(17.0);
    if item.icon.is_empty() {
        let initial = item.title.chars().next().unwrap_or('?').to_string();
        slot.radius(5.0).fill(theme.accent).align_child(Center, Center)
            .child(Text::new(initial).font(fonts::BODY).size(12.0).color(theme.on_accent))
    } else {
        slot.fill(Image::contain(item.icon.clone()))
    }
}

// Keep the right third of the bar bounded. The overflow list keeps both mouse buttons.
pub fn strip(monitor: &Monitor, theme: &Theme, available: f32) -> Option<Rectangle> {
    let tray = Tray::read();
    if tray.items.is_empty() { return None; }
    let slots = ((available / SLOT).floor() as usize).clamp(1, 9);
    let overflow = tray.items.len() > slots;
    let count = if overflow { slots - 1 } else { tray.items.len() };
    let mut icons: Vec<Box<dyn Widget>> = Vec::new();
    if overflow {
        let output = monitor.name.clone();
        icons.push(Box::new(Rectangle::new().width(SLOT).height(SLOT)
            .cursor(Pointer).align_child(Center, Center)
            .child(Text::new("•••").size(12.0).font(fonts::BODY).color(theme.accent))
            .on_click(move |_| {
                let mut tray = Tray::write();
                tray.generation += 1;
                tray.monitor = output.clone();
                tray.hover = None;
                tray.menu = tray.items.iter().skip(count).map(|item| Entry {
                    label: item.title.clone(), action: Action::App(item.clone()),
                }).collect();
            })));
    }
    for item in tray.items.iter().take(count) {
        let output = monitor.name.clone();
        let key = item.key.clone();
        icons.push(Box::new(Rectangle::new().width(SLOT).height(SLOT).cursor(Pointer)
            .align_child(Center, Center).child(image(item, theme))
            .on_click(move |button| open(key.clone(), button, vec![0], output.clone()))));
    }
    let width = SLOT * icons.len() as f32;
    Some(Rectangle::new().width(width + 8.0).height(SLOT).radius(Full)
        .fill(theme.surface).align_child(Center, Center)
        .child(Row::new(icons).width(width).height(SLOT).align(Center)))
}

pub fn menu(monitor: &Monitor) -> LayerWindow {
    let tray = Tray::read();
    let window = LayerWindow::new().width(Full).height(Full)
        .layer(Layer::Overlay).space(Zone::Ignore).namespace("suzuha-tray");
    if tray.menu.is_empty() || tray.monitor != monitor.name {
        return window.visible(false);
    }

    let theme = theme::current();
    let bottom = Settings::read().text("bar_position") == "bottom";
    let offset = bar::height() + 6.0;
    let width = (monitor.width as f32 - 24.0).clamp(100.0, 300.0);
    let mut rows: Vec<Box<dyn Widget>> = Vec::new();
    let mut height = 0.0;
    for (index, entry) in tray.menu.iter().enumerate() {
        if entry.label.is_empty() {
            height += 9.0;
            rows.push(Box::new(Rectangle::new().width(Parent).height(9.0)
                .align_child(Center, Center)
                .child(Rectangle::new().width(width - 34.0).height(1.0).fill(theme.border))));
            continue;
        }
        let enabled = !matches!(entry.action, Action::None);
        let hovered = enabled && tray.hover == Some(index);
        let text = Text::new(entry.label.clone()).size(13.0).font(fonts::BODY)
            .color(if enabled { theme.text } else { theme.muted_text });
        let mut contents: Vec<Box<dyn Widget>> = Vec::new();
        if let Action::App(item) = &entry.action {
            contents.push(Box::new(image(item, &theme)));
        }
        contents.push(Box::new(text));
        let mut row = Rectangle::new().width(Parent).height(32.0).radius(8.0)
            .fill(if hovered { theme.selected_surface } else { theme.surface })
            .padding(Padding { left: 10.0, right: 10.0, ..Default::default() })
            .align_child(Start, Center).clip()
            .child(Row::new(contents).height(Parent).align(Center).gap(10.0));
        if enabled {
            let action = entry.action.clone();
            let output = monitor.name.clone();
            row = row.cursor(Pointer).on_hover(move |inside| {
                let mut tray = Tray::write();
                if inside { tray.hover = Some(index); }
                else if tray.hover == Some(index) { tray.hover = None; }
            }).on_click(move |button| activate(action.clone(), button, output.clone()));
        }
        height += 32.0;
        rows.push(Box::new(row));
    }
    let max_height = (monitor.height as f32 - offset - 20.0).max(44.0);
    let panel = Rectangle::new().width(width).height((height + 12.0_f32).min(max_height))
        .fill(theme.surface).border(1.0, theme.border).radius(14.0).padding(6.0)
        .on_click(|_| {})
        .child(ScrollArea::new("app-tray", Column::new(rows).width(Parent).height(height)));
    let padding = Padding {
        top: if bottom { 0.0 } else { offset },
        bottom: if bottom { offset } else { 0.0 },
        right: 14.0, left: 0.0,
    };
    let outer = Rectangle::new().width(Parent).height(Parent).padding(padding)
        .on_click(|_| close());
    let outer = if bottom { outer.align_child(End, End) } else { outer.align_child(End, Start) };
    window.keyboard(Keyboard::Exclusive)
        .on_key(|key| { if key == Key::Escape { close(); } })
        .child(outer.child(panel))
}
