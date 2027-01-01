"""Run under dbus-run-session. A test application exports an SNI and a DBusMenu."""
import os
from pathlib import Path
import subprocess
import threading
import time

import gi

gi.require_version("GdkPixbuf", "2.0")
from gi.repository import GdkPixbuf, Gio, GLib

V = GLib.Variant
API = "org.myrice.Tray"
WATCHER = "org.kde.StatusNotifierWatcher"
ITEM = "org.kde.StatusNotifierItem"
MENU = "com.canonical.dbusmenu"
XML = f"""<node>
<interface name="{ITEM}">
  <method name="Activate"><arg type="i"/><arg type="i"/></method>
  <method name="SecondaryActivate"><arg type="i"/><arg type="i"/></method>
  <method name="ContextMenu"><arg type="i"/><arg type="i"/></method>
  <property name="Title" type="s" access="read"/>
  <property name="Status" type="s" access="read"/>
  <property name="IconPixmap" type="a(iiay)" access="read"/>
  <property name="Menu" type="o" access="read"/>
</interface>
<interface name="{MENU}">
  <method name="AboutToShow"><arg type="i"/><arg type="b" direction="out"/></method>
  <method name="GetLayout">
    <arg type="i"/><arg type="i"/><arg type="as"/>
    <arg type="u" direction="out"/><arg type="(ia{{sv}}av)" direction="out"/>
  </method>
  <method name="Event"><arg type="i"/><arg type="s"/><arg type="v"/><arg type="u"/></method>
</interface>
</node>"""
properties = dict(Title=V("s", "Demo"), Status=V("s", "Active"),
                  IconPixmap=V("a(iiay)", [(1, 1, bytes([255, 12, 34, 56]))]), Menu=V("o", "/Menu"))
seen = []


def method(bus, sender, path, interface, member, args, call):
    seen.append((member, args.unpack()))
    if member == "Event":
        properties["Title"] = V("s", "Selected")
        bus.emit_signal(None, "/Indicator", ITEM, "NewTitle", None)
    if member == "AboutToShow":
        call.return_value(V("(b)", (True,)))
    elif member == "GetLayout":
        parent = args.unpack()[0]
        kids = [V("(ia{sv}av)", (4, {"label": V("s", "_Quit")}, [])),
                V("(ia{sv}av)", (5, {"label": V("s", "Hidden"), "visible": V("b", False)}, []))]
        if parent == 0:
            kids.append(V("(ia{sv}av)", (6, {"label": V("s", "_More"),
                                             "children-display": V("s", "submenu")}, [])))
        call.return_value(V("(u(ia{sv}av))", (1, (parent, {}, kids))))
    else:
        call.return_value(None)


def wait_for(check):
    for _ in range(100):
        if check():
            return
        time.sleep(.04)
    raise AssertionError(f"timeout, calls received: {seen}")


def invoke(member, args=None, dest=API, path="/org/myrice/Tray"):
    return bus.call_sync(dest, path, dest, member, args, None, 0, 5000, None).unpack()


def items():
    return invoke("List")[0]


bus = Gio.bus_get_sync(Gio.BusType.SESSION)
app = Gio.DBusConnection.new_for_address_sync(
    os.environ["DBUS_SESSION_BUS_ADDRESS"],
    Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION,
    None, None)
node = Gio.DBusNodeInfo.new_for_xml(XML)
for path in ["/Indicator", "/StatusNotifierItem"]:
    app.register_object(path, node.lookup_interface(ITEM), method,
                        lambda b, s, p, i, prop: properties[prop], None)
app.register_object("/Menu", node.lookup_interface(MENU), method, None, None)
loop = GLib.MainLoop()
threading.Thread(target=loop.run, daemon=True).start()
service = subprocess.Popen(["/usr/bin/python3", "scripts/suzuha-tray.py"])
try:
    subprocess.run(["gdbus", "wait", "--session", "--timeout", "8", API], check=True)
    for name in ["/Indicator", "/Indicator", app.get_unique_name()]:
        app.call_sync(WATCHER, "/StatusNotifierWatcher", WATCHER, "RegisterStatusNotifierItem",
                      V("(s)", (name,)), None, 0, 3000, None)
    wait_for(lambda: len(items()) == 2)
    registered = bus.call_sync(WATCHER, "/StatusNotifierWatcher", "org.freedesktop.DBus.Properties",
                               "GetAll", V("(s)", (WATCHER,)), None, 0, 3000, None).unpack()[0]
    assert registered["IsStatusNotifierHostRegistered"]
    assert len(registered["RegisteredStatusNotifierItems"]) == 2
    key, png, title = items()[0]
    assert title == "Demo" and key == app.get_unique_name() + "/Indicator"
    assert GdkPixbuf.Pixbuf.new_from_file(png).get_pixels()[:4] == bytes([12, 34, 56, 255])
    if "TRAY_TEST_MANIFEST" in os.environ:
        subprocess.run(["cargo", "test", "--offline", "--manifest-path",
                        os.environ["TRAY_TEST_MANIFEST"], "app_tray::tray_bridge"], check=True, timeout=60)
        assert any(m == "Event" and a[:2] == (4, "clicked") for m, a in seen)
        seen.clear()
    for button, member in [("left", "Activate"), ("middle", "SecondaryActivate")]:
        assert invoke("Open", V("(ssi)", (key, button, 0))) == ([],)
        wait_for(lambda: (member, (0, 0)) in seen)
    rows = invoke("Open", V("(ssi)", (key, "right", 0)))[0]
    assert rows == [(4, "Quit", True, False), (6, "More", True, True)], rows
    assert invoke("Open", V("(ssi)", (key, "right", 6)))[0] == rows[:1]
    invoke("Select", V("(si)", (key, 4)))
    wait_for(lambda: any(m == "Event" and a[:2] == (4, "clicked") for m, a in seen))
    properties["Menu"] = V("o", "/")
    properties["Title"] = V("s", "Changed")
    app.emit_signal(None, "/Indicator", ITEM, "NewTitle", None)
    wait_for(lambda: items()[0][2] == "Changed")
    invoke("Open", V("(ssi)", (key, "right", 0)))
    wait_for(lambda: ("ContextMenu", (0, 0)) in seen)
    properties["Status"] = V("s", "Passive")
    app.emit_signal(None, "/Indicator", ITEM, "NewStatus", V("(s)", ("Passive",)))
    wait_for(lambda: len(items()) == 1)
    app.close_sync(None)
    wait_for(lambda: not items())
    assert not Path(png).exists()
finally:
    service.terminate()
    service.wait(timeout=4)
    loop.quit()
