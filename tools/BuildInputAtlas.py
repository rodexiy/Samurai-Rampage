"""Packs Kenney Input Prompts icons into white sprite sheets and writes the Luau lookup table.

Usage:
    python tools/BuildInputAtlas.py <kenney_input_prompts_folder> [sheet_ids.json]

The Kenney pack (CC0, https://kenney.nl/assets/input-prompts) is not committed; only the generated
sheets in assets/input-icons and src/ReplicatedStorage/InputIconAtlas.luau are.
sheet_ids.json is a list of "rbxassetid://..." strings, one per generated sheet, in order.
"""

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUTPUT_IMAGES = ROOT / "assets" / "input-icons"
OUTPUT_MODULE = ROOT / "src" / "ReplicatedStorage" / "InputIconAtlas.luau"
CELL = 128
SHEET = 1024
PER_ROW = SHEET // CELL
PER_SHEET = PER_ROW * PER_ROW

KEYBOARD = {
    **{chr(c): f"keyboard_{chr(c).lower()}" for c in range(ord("A"), ord("Z") + 1)},
    **{name: f"keyboard_{i}" for i, name in enumerate(
        ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"])},
    **{f"F{i}": f"keyboard_f{i}" for i in range(1, 13)},
    "Up": "keyboard_arrow_up",
    "Down": "keyboard_arrow_down",
    "Left": "keyboard_arrow_left",
    "Right": "keyboard_arrow_right",
    "LeftShift": "keyboard_shift",
    "RightShift": "keyboard_shift",
    "LeftControl": "keyboard_ctrl",
    "RightControl": "keyboard_ctrl",
    "LeftAlt": "keyboard_alt",
    "RightAlt": "keyboard_alt",
    "Space": "keyboard_space",
    "Return": "keyboard_enter",
    "Tab": "keyboard_tab",
    "Escape": "keyboard_escape",
    "Backspace": "keyboard_backspace",
    "Delete": "keyboard_delete",
    "CapsLock": "keyboard_capslock",
    "Minus": "keyboard_minus",
    "Equals": "keyboard_equals",
    "Comma": "keyboard_comma",
    "Period": "keyboard_period",
    "Slash": "keyboard_slash_forward",
    "BackSlash": "keyboard_slash_back",
    "Semicolon": "keyboard_semicolon",
    "Quote": "keyboard_apostrophe",
    "Backquote": "keyboard_tilde",
    "LeftBracket": "keyboard_bracket_open",
    "RightBracket": "keyboard_bracket_close",
    "MouseButton1": "mouse_left",
    "MouseButton2": "mouse_right",
    "MouseButton3": "mouse_scroll",
    "MouseWheel": "mouse_scroll_vertical",
    "MouseMovement": "mouse_move",
    "Mouse": "mouse",
    "Arrows": "keyboard_arrows",
}

XBOX = {
    "ButtonA": "xbox_button_a",
    "ButtonB": "xbox_button_b",
    "ButtonX": "xbox_button_x",
    "ButtonY": "xbox_button_y",
    "ButtonL1": "xbox_lb",
    "ButtonR1": "xbox_rb",
    "ButtonL2": "xbox_lt",
    "ButtonR2": "xbox_rt",
    "ButtonL3": "xbox_stick_l_press",
    "ButtonR3": "xbox_stick_r_press",
    "ButtonSelect": "xbox_button_view",
    "ButtonStart": "xbox_button_menu",
    "DPadUp": "xbox_dpad_up",
    "DPadDown": "xbox_dpad_down",
    "DPadLeft": "xbox_dpad_left",
    "DPadRight": "xbox_dpad_right",
    "DPad": "xbox_dpad",
    "DPadHorizontal": "xbox_dpad_horizontal",
    "DPadVertical": "xbox_dpad_vertical",
    "Thumbstick1": "xbox_stick_l",
    "Thumbstick2": "xbox_stick_r",
}

PLAYSTATION = {
    "ButtonA": "playstation_button_cross",
    "ButtonB": "playstation_button_circle",
    "ButtonX": "playstation_button_square",
    "ButtonY": "playstation_button_triangle",
    "ButtonL1": "playstation_trigger_l1",
    "ButtonR1": "playstation_trigger_r1",
    "ButtonL2": "playstation_trigger_l2",
    "ButtonR2": "playstation_trigger_r2",
    "ButtonL3": "playstation_stick_l_press",
    "ButtonR3": "playstation_stick_r_press",
    "ButtonSelect": "playstation5_button_create",
    "ButtonStart": "playstation5_button_options",
    "DPadUp": "playstation_dpad_up",
    "DPadDown": "playstation_dpad_down",
    "DPadLeft": "playstation_dpad_left",
    "DPadRight": "playstation_dpad_right",
    "DPad": "playstation_dpad",
    "DPadHorizontal": "playstation_dpad_horizontal",
    "DPadVertical": "playstation_dpad_vertical",
    "Thumbstick1": "playstation_stick_l",
    "Thumbstick2": "playstation_stick_r",
}

FAMILIES = {
    "Keyboard": ("Keyboard & Mouse", KEYBOARD),
    "Xbox": ("Xbox Series", XBOX),
    "PlayStation": ("PlayStation Series", PLAYSTATION),
}


def load_white(path: Path) -> Image.Image:
    image = Image.open(path).convert("RGBA")
    if image.size != (CELL, CELL):
        image = image.resize((CELL, CELL), Image.LANCZOS)
    white = Image.new("RGBA", image.size, (255, 255, 255, 0))
    white.putalpha(image.getchannel("A"))
    return white


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    source = Path(sys.argv[1])
    ids = json.loads(Path(sys.argv[2]).read_text()) if len(sys.argv) > 2 else []

    cells: list[Image.Image] = []
    slots: dict[str, int] = {}
    table: dict[str, dict[str, dict[str, int]]] = {}

    def slot_for(folder: Path, file: str) -> int | None:
        path = folder / f"{file}.png"
        if not path.exists():
            return None
        key = str(path)
        if key not in slots:
            slots[key] = len(cells)
            cells.append(load_white(path))
        return slots[key]

    for family, (folder_name, mapping) in FAMILIES.items():
        folder = source / folder_name / "Double"
        table[family] = {"Filled": {}, "Outline": {}}
        for name, file in mapping.items():
            filled = slot_for(folder, file)
            if filled is None:
                sys.exit(f"Missing icon: {folder / file}.png")
            outline = slot_for(folder, f"{file}_outline")
            table[family]["Filled"][name] = filled
            table[family]["Outline"][name] = filled if outline is None else outline

    OUTPUT_IMAGES.mkdir(parents=True, exist_ok=True)
    sheet_count = (len(cells) + PER_SHEET - 1) // PER_SHEET
    for index in range(sheet_count):
        sheet = Image.new("RGBA", (SHEET, SHEET), (255, 255, 255, 0))
        for offset, cell in enumerate(cells[index * PER_SHEET:(index + 1) * PER_SHEET]):
            sheet.paste(cell, ((offset % PER_ROW) * CELL, (offset // PER_ROW) * CELL))
        sheet.save(OUTPUT_IMAGES / f"InputIcons{index + 1}.png", optimize=True)

    if ids and len(ids) != sheet_count:
        sys.exit(f"Expected {sheet_count} sheet ids, got {len(ids)}")

    lines = [
        "-- Generated by tools/BuildInputAtlas.py from Kenney Input Prompts (CC0, www.kenney.nl). Do not edit.",
        "export type Icon = { Sheet: number, X: number, Y: number }",
        "export type Style = \"Filled\" | \"Outline\"",
        "export type Family = \"Keyboard\" | \"Xbox\" | \"PlayStation\"",
        "",
        "local Atlas: {",
        "\tCellSize: number,",
        "\tSheets: { string },",
        "\tIcons: { [Family]: { [Style]: { [string]: Icon } } },",
        "} = {",
        f"\tCellSize = {CELL},",
        "\tSheets = {",
    ]
    for index in range(sheet_count):
        lines.append(f"\t\t\"{ids[index] if ids else ''}\",")
    lines.append("\t},")
    lines.append("\tIcons = {")
    for family, styles in table.items():
        lines.append(f"\t\t{family} = {{")
        for style, icons in styles.items():
            lines.append(f"\t\t\t{style} = {{")
            for name, slot in icons.items():
                local = slot % PER_SHEET
                lines.append(
                    f"\t\t\t\t{name} = {{ Sheet = {slot // PER_SHEET + 1}, "
                    f"X = {(local % PER_ROW) * CELL}, Y = {(local // PER_ROW) * CELL} }},"
                )
            lines.append("\t\t\t},")
        lines.append("\t\t},")
    lines.append("\t},")
    lines.append("}")
    lines.append("")
    lines.append("return Atlas")
    OUTPUT_MODULE.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(cells)} icons in {sheet_count} sheets")


if __name__ == "__main__":
    main()
