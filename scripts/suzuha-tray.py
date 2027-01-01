#!/usr/bin/python3
"""StatusNotifier watcher and host. Suzuha renders the bar and menus."""
import hashlib
import os
import re
import time
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib, Gtk

V = GLib.Variant
WATCHER = "org.kde.StatusNotifierWatcher"
WATCH_PATH = "/StatusNotifierWatcher"
ITEM = "org.kde.StatusNotifierItem"
HOST = "org.kde.StatusNotifierHost.MyRice"
API = "org.myrice.Tray"
PATH = "/org/myrice/Tray"
PROPS = "org.freedesktop.DBus.Properties"
DBUS = "org.freedesktop.DBus"
MENU = "com.canonical.dbusmenu"
CACHE = Path(os.environ["XDG_RUNTIME_DIR"]) / "my-rice-tray"

XML = f"""<node>
<interface name="{WATCHER}">
  <method name="RegisterStatusNotifierItem"><arg type="s" direction="in"/></method>
  <method name="RegisterStatusNotifierHost"><arg type="s" direction="in"/></method>
  <property name="RegisteredStatusNotifierItems" type="as" access="read"/>
  <property name="IsStatusNotifierHostRegistered" type="b" access="read"/>
  <property name="ProtocolVersion" type="i" access="read"/>
  <signal name="StatusNotifierItemRegistered"><arg type="s"/></signal>
  <signal name="StatusNotifierItemUnregistered"><arg type="s"/></signal>
  <signal name="StatusNotifierHostRegistered"/>
  <signal name="StatusNotifierHostUnregistered"/>
</interface>
<interface name="{API}">
  <method name="List"><arg type="a(sss)" direction="out"/></method>
  <method name="Open">
    <arg type="s" direction="in"/><arg type="s" direction="in"/><arg type="i" direction="in"/>
    <arg type="a(isbb)" direction="out"/>
  </method>
  <method name="Select"><arg type="s" direction="in"/><arg type="i" direction="in"/></method>
  <signal name="Changed"/>
</interface>
</node>"""


def pixmap(images):
    # SNI sends A,R,G,B octets in network order. Prefer a small HiDPI image.
    candidates = [(w, h, data) for w, h, data in images
                  if 0 < w <= 512 and 0 < h <= 512 and len(data) == w*h*4]
    if not candidates:
        return None
    w, h, data = min(candidates, key=lambda p: abs(p[0]-36))
    rgba = bytearray(data)
    for channel in range(4):
        rgba[channel::4] = bytes(data[(channel+1) % 4::4])
    return GdkPixbuf.Pixbuf.new_from_bytes(
        GLib.Bytes.new(bytes(rgba)), GdkPixbuf.Colorspace.RGB, True, 8, w, h, 4*w)


def icon(props):
    theme = Gtk.IconTheme.new()
    theme.set_custom_theme("Tela-circle-dracula")
    extra = props.get("IconThemePath", "")
    if os.path.isabs(extra):
        theme.prepend_search_path(extra)
    keys = ["AttentionIcon", "Icon"] if props.get("Status") == "NeedsAttention" else ["Icon"]
    for key in keys:
        name = props.get(key + "Name", "")
        image = pixmap(props.get(key + "Pixmap", []))
        if not image and name:
            try:
                if os.path.isabs(name) and Path(name).is_file():
                    image = GdkPixbuf.Pixbuf.new_from_file_at_scale(name, 36, 36, True)
                else:
                    image = theme.load_icon(name, 36, Gtk.IconLookupFlags.FORCE_SIZE)
            except GLib.Error:
                continue
        if image:
            ok, data = image.save_to_bufferv("png", [], [])
            if ok:
                path = CACHE / (hashlib.sha256(data).hexdigest() + ".png")
                if not path.exists():
                    path.write_bytes(data)
                return str(path)
    return ""


def menu_rows(children):
    rows = []
    for number, props, nested in children:
        if not props.get("visible", True):
            continue
        if props.get("type") == "separator":
            rows.append((number, "", False, False))
            continue
        label = re.sub(r"_(.)", r"\1", props.get("label", "")).strip()
        if not label:
            continue
        if props.get("toggle-state") == 1:
            label = "✓  " + label
        branch = bool(nested) or props.get("children-display") == "submenu"
        rows.append((number, label, props.get("enabled", True), branch))
    return rows


class Tray:
    def __init__(self):
        CACHE.mkdir(mode=0o700, exist_ok=True)
        self.bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        self.items = {}
        self.owner = None
        self.node = Gio.DBusNodeInfo.new_for_xml(XML)
        for path, name in [(WATCH_PATH, WATCHER), (PATH, API)]:
            self.bus.register_object(path, self.node.lookup_interface(name), self.method, self.prop, None)
        self.subscribe(DBUS, "NameOwnerChanged", self.owner_changed, DBUS)
        self.subscribe(WATCHER, "StatusNotifierItemRegistered", self.external)
        self.subscribe(WATCHER, "StatusNotifierItemUnregistered", self.external)
        self.subscribe(ITEM, None, self.changed)
        self.subscribe(PROPS, "PropertiesChanged", self.changed)
        self.request(HOST, 4)
        # Queue behind an existing watcher and become its host without replacing it.
        self.request(WATCHER, 0)
        owner = self.bus.call_sync(DBUS, "/org/freedesktop/DBus", DBUS, "GetNameOwner",
                                   V("(s)", (WATCHER,)), None, 0, 1500, None).unpack()[0]
        self.attach(owner)
        self.request(API, 4)
        self.publish()

    def request(self, name, flags):
        result = self.bus.call_sync(DBUS, "/org/freedesktop/DBus", DBUS, "RequestName",
                                    V("(su)", (name, flags)), None, 0, 1500, None)
        if result.unpack()[0] not in (1, 2, 4):
            raise RuntimeError(f"{name} already in use")

    def subscribe(self, iface, signal, callback, sender=None):
        self.bus.signal_subscribe(sender, iface, signal, None, None, 0, callback)

    def call(self, dest, path, iface, name, args, then=None):
        def done(bus, result):
            try:
                reply = bus.call_finish(result).unpack()
            except GLib.Error:
                reply = None
            if then:
                then(reply)
        self.bus.call(dest, path, iface, name, args, None, Gio.DBusCallFlags.NO_AUTO_START,
                      1500, None, done)

    def attach(self, owner):
        if owner == self.owner:
            return
        self.owner = owner
        if owner == self.bus.get_unique_name():
            self.bus.emit_signal(None, WATCH_PATH, WATCHER, "StatusNotifierHostRegistered", None)
            return
        self.call(owner, WATCH_PATH, WATCHER, "RegisterStatusNotifierHost", V("(s)", (HOST,)))
        def initial(reply):
            if reply and self.owner == owner:
                for item in reply[0]:
                    self.register(item)
        self.call(owner, WATCH_PATH, PROPS, "Get", V("(ss)", (WATCHER, "RegisteredStatusNotifierItems")), initial)

    def external(self, bus, sender, path, iface, signal, params):
        if sender != self.owner or sender == bus.get_unique_name():
            return
        key, = params.unpack()
        if signal == "StatusNotifierItemRegistered":
            self.register(key)
        else:
            self.remove(key if "/" in key else key + "/StatusNotifierItem")

    def owner_changed(self, bus, sender, path, iface, signal, params):
        name, old, new = params.unpack()
        if name == WATCHER and new:
            self.attach(new)
        if old:
            for key, item in list(self.items.items()):
                if item["dest"] == name or item.get("owner") == name:
                    self.remove(key)

    def prop(self, bus, sender, path, iface, name):
        return {"RegisteredStatusNotifierItems": V("as", list(self.items)),
                "IsStatusNotifierHostRegistered": V("b", True),
                "ProtocolVersion": V("i", 0)}[name]

    def notify(self, signal, key):
        if self.owner == self.bus.get_unique_name():
            self.bus.emit_signal(None, WATCH_PATH, WATCHER, signal, V("(s)", (key,)))

    def publish(self):
        self.bus.emit_signal(None, PATH, API, "Changed", None)
        used = {item.get("icon") for item in self.items.values()}
        for path in CACHE.glob("*.png"):
            if str(path) not in used:
                path.unlink(missing_ok=True)

    def remove(self, key):
        if self.items.pop(key, None):
            self.notify("StatusNotifierItemUnregistered", key)
            self.publish()

    def register(self, key):
        dest, _, suffix = key.partition("/")
        path = "/" + (suffix or "StatusNotifierItem")
        if not Gio.dbus_is_name(dest) or not GLib.Variant.is_object_path(path):
            return
        key = dest + path
        if key in self.items:
            return
        item = self.items[key] = dict(dest=dest, path=path)
        self.notify("StatusNotifierItemRegistered", key)

        def ready(reply):
            if self.items.get(key) is not item:
                return
            if not reply:
                self.remove(key)
                return
            item["owner"] = reply[0]
            self.refresh(key, item)
        self.call(DBUS, "/org/freedesktop/DBus", DBUS, "GetNameOwner", V("(s)", (dest,)), ready)

    def changed(self, bus, sender, path, iface, signal, params):
        for key, item in self.items.items():
            if item.get("owner") == sender and item["path"] == path:
                self.refresh(key, item)

    def refresh(self, key, item):
        if item.get("loading"):
            item["again"] = True
            return
        item["loading"] = True
        def loaded(reply):
            if self.items.get(key) is not item:
                return
            item["loading"] = False
            if reply:
                props = reply[0]
                item["props"] = props
                item["icon"] = icon(props)
                self.publish()
            if item.pop("again", False):
                self.refresh(key, item)
        self.call(item["owner"], item["path"], PROPS, "GetAll", V("(s)", (ITEM,)), loaded)

    def method(self, bus, sender, path, iface, method, params, invocation):
        args = params.unpack()
        if method == "RegisterStatusNotifierItem":
            self.register(sender + args[0] if args[0].startswith("/") else args[0])
        elif method == "RegisterStatusNotifierHost":
            bus.emit_signal(None, WATCH_PATH, WATCHER, "StatusNotifierHostRegistered", None)
        elif method == "List":
            rows = [(key, item["icon"], item["props"].get("Title") or item["props"].get("Id") or "?")
                    for key, item in self.items.items() if "icon" in item
                    and item["props"].get("Status") != "Passive"]
            invocation.return_value(V("(a(sss))", (rows,)))
            return
        elif method == "Open":
            self.open(self.items.get(args[0]), args[1], args[2], invocation)
            return
        elif method == "Select":
            item = self.items.get(args[0])
            if item and item.get("props", {}).get("Menu", "/") != "/":
                event = (args[1], "clicked", V("i", 0), int(time.monotonic()*1000) & 0xffffffff)
                self.call(item["owner"], item["props"]["Menu"], MENU, "Event", V("(isvu)", event))
        invocation.return_value(None)

    def open(self, item, action, parent, invocation):
        def finish(rows=()):
            invocation.return_value(V("(a(isbb))", (list(rows),)))
        if not item or "props" not in item:
            finish()
            return
        props = item["props"]
        menu = props.get("Menu", "/")
        dest = item["owner"]
        def fallback():
            self.call(dest, item["path"], ITEM, "ContextMenu", V("(ii)", (0, 0)))
            finish()
        def layout(reply):
            if not reply:
                fallback()
                return
            finish(menu_rows(reply[1][2]))
        def show():
            if menu in ("/", "/NO_DBUSMENU"):
                fallback()
                return
            self.call(dest, menu, MENU, "AboutToShow", V("(i)", (parent,)),
                      lambda _: self.call(dest, menu, MENU, "GetLayout", V("(iias)", (parent, 1, [])), layout))
        if action == "middle":
            self.call(dest, item["path"], ITEM, "SecondaryActivate", V("(ii)", (0, 0)))
            finish()
        elif action == "left" and not props.get("ItemIsMenu"):
            self.call(dest, item["path"], ITEM, "Activate", V("(ii)", (0, 0)),
                      lambda reply: show() if reply is None else finish())
        else:
            show()


if __name__ == "__main__":
    tray = Tray()
    GLib.MainLoop().run()
