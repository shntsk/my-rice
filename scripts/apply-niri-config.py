#!/usr/bin/env python3
"""Replace the root Niri keybind block with the managed include, preserving other settings."""

from __future__ import annotations

import re
import sys
from pathlib import Path


def remove_named_blocks(text: str, name: str) -> str:
    pattern = re.compile(rf"(?m)^[ \t]*{re.escape(name)}[ \t]*\{{")
    while True:
        match = pattern.search(text)
        if not match:
            return text

        opening = text.find("{", match.start(), match.end())
        depth = 0
        state = "normal"
        escaped = False
        index = opening

        while index < len(text):
            char = text[index]
            nxt = text[index + 1] if index + 1 < len(text) else ""

            if state == "line-comment":
                if char == "\n":
                    state = "normal"
            elif state == "block-comment":
                if char == "*" and nxt == "/":
                    state = "normal"
                    index += 1
            elif state == "quoted":
                if escaped:
                    escaped = False
                elif char == "\\":
                    escaped = True
                elif char == '"':
                    state = "normal"
            else:
                if char == "/" and nxt == "/":
                    state = "line-comment"
                    index += 1
                elif char == "/" and nxt == "*":
                    state = "block-comment"
                    index += 1
                elif char == '"':
                    state = "quoted"
                elif char == "{":
                    depth += 1
                elif char == "}":
                    depth -= 1
                    if depth == 0:
                        end = index + 1
                        if end < len(text) and text[end] == "\n":
                            end += 1
                        start = text.rfind("\n", 0, match.start()) + 1
                        text = text[:start] + text[end:]
                        break
            index += 1
        else:
            raise SystemExit(f"Unclosed {name} block in Niri config")


def block_bounds(text: str, name: str) -> tuple[int, int] | None:
    match = re.search(rf'(?m)(?:^|[;}}])[ \t]*{name}[ \t]*\{{', text)
    if not match:
        return None
    opening = text.find("{", match.start(), match.end())
    depth = 0
    state = "normal"
    escaped = False
    index = opening
    while index < len(text):
        char = text[index]
        nxt = text[index + 1] if index + 1 < len(text) else ""
        if state == "line-comment":
            if char == "\n":
                state = "normal"
        elif state == "block-comment":
            if char == "*" and nxt == "/":
                state = "normal"
                index += 1
        elif state == "quoted":
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                state = "normal"
        else:
            if char == "/" and nxt == "/":
                state = "line-comment"
                index += 1
            elif char == "/" and nxt == "*":
                state = "block-comment"
                index += 1
            elif char == '"':
                state = "quoted"
            elif char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    closing = index
                    break
        index += 1
    else:
        raise SystemExit(f"Unclosed {name} block in Niri config")

    return opening, closing


def enable_taps(text: str) -> str:
    """Keep keyboard, mouse, scrolling and acceleration preferences intact."""
    taps = '        tap\n        tap-button-map "left-right-middle"'
    pad = '    touchpad {\n' + taps + '\n    }'
    bounds = block_bounds(text, "input")
    if bounds is None:
        return 'input {\n' + pad + '\n}\n\n' + text
    start, end = bounds
    body = text[start + 1:end]
    bounds = block_bounds(body, "touchpad")
    if bounds is None:
        body = body.rstrip() + '\n' + pad + '\n'
    else:
        left, right = bounds
        current = body[left + 1:right]
        # Strip only active settings that disable or remap taps, including inline KDL.
        current = re.sub(
            r'(?m)(^|(?<=;))[ \t]*(?:off|disabled-on-external-mouse|tap(?:[ \t]+(?:true|false))?'
            r'|tap-button-map[ \t]+"[^"\n]*")[ \t]*(?:;|(?=//)|\n|$)',
            '', current,
        )
        body = body[:left + 1] + current.rstrip() + '\n' + taps + '\n    ' + body[right:]
    return text[:start + 1] + body + text[end:]


def ensure_environment_variable(text: str, name: str, value: str) -> str:
    """Add or replace one root-level Niri environment assignment."""
    bounds = block_bounds(text, "environment")
    assignment = f'{name} "{value}"'
    if bounds is None:
        return f'environment {{\n    {assignment}\n}}\n\n' + text
    opening, closing = bounds
    block = text[opening + 1:closing]
    key_pattern = re.compile(rf'(?m)^([ \t]*){re.escape(name)}[ \t]+.*$')
    existing = key_pattern.search(block)
    if existing:
        block = block[:existing.start()] + f'    {assignment}' + block[existing.end():]
    else:
        block = block.rstrip() + f'\n    {assignment}\n'
    return text[:opening + 1] + block + text[closing:]


def main() -> None:
    if len(sys.argv) == 3 and sys.argv[1] == "--strip-binds":
        config = Path(sys.argv[2])
        if not config.is_file():
            raise SystemExit(f"Niri config not found: {config}")
        config.write_text(remove_named_blocks(config.read_text(), "binds"))
        return

    if len(sys.argv) != 3:
        raise SystemExit("usage: apply-niri-config.py CONFIG_KDL HELIUM_BIN | --strip-binds CONFIG_KDL")

    config = Path(sys.argv[1])
    helium_bin = sys.argv[2]
    if not config.is_file():
        raise SystemExit(f"Niri config not found: {config}")

    text = config.read_text()
    text = remove_named_blocks(text, "binds")
    text = enable_taps(text)
    text = ensure_environment_variable(text, "QT_QPA_PLATFORMTHEME", "kde")
    text = ensure_environment_variable(text, "BROWSER", helium_bin)

    # Session init starts the supervised shell after importing the Wayland environment.
    text = re.sub(
        r'(?m)^[ \t]*spawn-at-startup[ \t]+"(?:[^"\n]*/)?amane"[ \t]+"run"[ \t]*;?[ \t]*(?://[^\n]*)?(?:\n|$)',
        "",
        text,
    )

    required = [
        'spawn-at-startup "xwayland-satellite"',
        'spawn-at-startup "/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1"',
        f'spawn-at-startup "{Path.home()}/.local/bin/my-rice-session-init.sh"',
        'include "wallbash.kdl"',
        'include "keybinds.kdl"',
        'include "window-rules.kdl"',
    ]

    active = {
        line.strip()
        for line in text.splitlines()
        if line.strip() and not line.lstrip().startswith("//")
    }

    missing = [line for line in required if line not in active]
    if missing:
        text = text.rstrip() + "\n\n" + "\n".join(missing) + "\n"

    config.write_text(text)


if __name__ == "__main__":
    main()
