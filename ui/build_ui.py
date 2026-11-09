"""Specs for the hangar windows, built with the roblox-ui skill.

    python ui/build_ui.py            # writes ui/specs/*.json, then build + verify:
    python skills/roblox-ui/scripts/ui_build.py ui/specs/GhostBuyerHUD.json --out src/ui --model
    python skills/roblox-ui/scripts/ui_build.py ui/specs/GhostBuyerHUD.json --out ui/build --png --luau
    python skills/roblox-ui/scripts/verify_ui.py ui/specs/GhostBuyerHUD.json

Every label the code fills in ships as "<unbound>" with its longest real values in "samples".
The controllers (src/client/Controllers/GhostBuyerController, RackFullController) clone nothing:
the cards are all here, and empty ones are hidden.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT.parent / "skills" / "roblox-ui" / "scripts"))

from ui_kit import TOUCH_H, button, label, page  # noqa: E402

THEME = "../holding.theme.json"
U = "<unbound>"

W, H = 1200, 680
SIDE = 24
HEADER_H = 70


def text_button(name, text, colour, size, scale=0.42, samples=None, **kw):
    lab = label(text, [1, 0, 1, 0], scale=scale, name="Text")
    if samples:
        lab["samples"] = samples
    return button(name, colour, size, [lab], **kw)


def window(title, children, close, size=None, header="gold"):
    kids = [
        {"type": "panel", "name": "Header", "colour": header,
         "size": [1, -2 * SIDE, 0, HEADER_H], "pos": [0.5, 0, 0, 14], "anchor": [0.5, 0],
         "children": [label(title, [1, -32, 1, 0], "ink", align="left", scale=0.62, name="Title", pos=[0, 16, 0, 0])]},
        *children,
    ]
    if close:
        kids.append(text_button("Close", "X", "red", [0, TOUCH_H, 0, TOUCH_H], scale=0.5,
                                pos=[1, 2, 0, -10], anchor=[1, 0], z=3, overhang=True,
                                closes=True))
    return {"type": "panel", "name": "Window", "colour": "panel", "modal": True,
            "size": [0, (size or (W, H))[0], 0, (size or (W, H))[1]], "pos": [0.5, 0, 0.5, 0],
            "anchor": [0.5, 0.5], "corner": 0.04, "children": kids}


def subtitle(samples):
    return {**label(U, [1, -2 * SIDE, 0, 32], "inkSoft", scale=0.75, name="Summary",
                    pos=[0.5, 0, 0, 14 + HEADER_H + 10], anchor=[0.5, 0]),
            "samples": samples}


def grid(name, cells, cols, cell_w, cell_h, top, gap=12):
    return {"type": "frame", "name": name, "transparent": True,
            "size": [1, -2 * SIDE, 0, cell_h * ((len(cells) + cols - 1) // cols) + gap],
            "pos": [0.5, 0, 0, top], "anchor": [0.5, 0],
            "layout": {"type": "grid", "cell": [cell_w, cell_h], "gap": gap, "cols": cols},
            "children": cells}


def line(name, y, h, colour, samples, scale=0.8, align="left"):
    return {**label(U, [1, 0, 0, h], colour, align=align, scale=scale, name=name, pos=[0, 0, 0, y]),
            "samples": samples}


# --------------------------------------------------------------------------- shared pieces
# Paged windows: 6 cards (3 x 2), PREV / NEXT and a page line at the bottom.
PAGE_COLS = 3
CARD_W = (W - 2 * SIDE - (PAGE_COLS - 1) * 12) // PAGE_COLS  # 376
FOOT_Y = H - 16 - TOUCH_H  # 576


def footer(samples):
    return [
        text_button("Prev", "PREV", "grey", [0, 200, 0, TOUCH_H], scale=0.36,
                    pos=[0, SIDE, 1, -16], anchor=[0, 1]),
        {**label(U, [0, 600, 0, 36], "inkSoft", scale=0.8, name="Page",
                 pos=[0.5, 0, 1, -16 - TOUCH_H // 2], anchor=[0.5, 0.5]), "samples": samples},
        text_button("Next", "NEXT", "grey", [0, 200, 0, TOUCH_H], scale=0.36,
                    pos=[1, -SIDE, 1, -16], anchor=[1, 1]),
    ]


# --------------------------------------------------------------------------- GHOST BUYER
# Up to 12 pads in a cell (MORE GHOSTS): 6 cards a page, the best ghosts first.
GB_TOP = 14 + HEADER_H + 10 + 32 + 12  # 138
GB_H = (FOOT_Y - 12 - GB_TOP - 12) // 2  # 207


def ghost_card(k):
    inner = GB_H - 20
    return {"type": "panel", "name": f"Ghost{k}", "colour": "panelAlt", "padding": 10,
            "size": [0, CARD_W, 0, GB_H],
            "children": [
                line("Name", 0, 28, "ink", ["FLIGHT ATTENDANT", "STILL WAITING"], scale=0.85),
                line("Rarity", 34, 26, "gold", ["LEGENDARY · RED-EYE", "RARE · CANCELLED"], scale=0.85),
                line("Info", 66, 25, "inkSoft", ["#123456 · 1980s · +135,000/h"], scale=0.9),
                text_button("Sell", U, "green", [1, 0, 0, TOUCH_H], scale=0.4,
                            samples=["SELL ✈ 135,000", "SURE? ✈ 135,000"],
                            pos=[0, 0, 0, inner - TOUCH_H]),
            ]}


ghost_buyer = page("GhostBuyerHUD", [window("GHOST BUYER", [
    subtitle(["12 GHOSTS IN YOUR CELL · +135,000/h IN ALL · TAP SELL TWICE"]),
    grid("Cards", [ghost_card(k) for k in range(1, 7)], PAGE_COLS, CARD_W, GB_H, GB_TOP),
    *footer(["PAGE 2/2"]),
], close=True)], theme=THEME)

# --------------------------------------------------------------------------- RACK FULL
# Up to 10 rack spots (BIGGER SUITCASE STORAGE) and 5 carried home (BIG BACKPACK): 10 cards a
# page, PREV and NEXT either side of SELL THE CHEAPEST.
RF_COLS, RF_W = 5, 220
RF_TOP = GB_TOP
RF_H = GB_H


def case_card(k):
    inner = RF_H - 20
    return {"type": "panel", "name": f"Case{k}", "colour": "panelAlt", "padding": 10,
            "size": [0, RF_W, 0, RF_H],
            "children": [
                line("Rarity", 0, 32, "gold", ["LEGENDARY", "UNCOMMON"], scale=0.85, align="center"),
                line("Tag", 40, 28, "ink", ["★ NEW", "ON RACK"], align="center"),
                # Smaller than the ghost cards' button: at 0.4 the price wraps onto a second line.
                text_button("Sell", U, "green", [1, 0, 0, TOUCH_H], scale=0.3,
                            samples=["SELL ✈ 40,000"],
                            pos=[0, 0, 0, inner - TOUCH_H]),
            ]}


rack_full = page("RackFullHUD", [window("RACK FULL", [
    subtitle(["THE RACK HOLDS 10 · SELL 5 MORE AND THE REST GO ON THE RACK"]),
    grid("Cards", [case_card(k) for k in range(1, 11)], RF_COLS, RF_W, RF_H, RF_TOP),
    text_button("Prev", "PREV", "grey", [0, 200, 0, TOUCH_H], scale=0.36,
                pos=[0, SIDE, 1, -16], anchor=[0, 1]),
    text_button("Cheapest", "SELL THE CHEAPEST", "gold", [0, 440, 0, TOUCH_H], scale=0.38,
                pos=[0.5, 0, 1, -16], anchor=[0.5, 1]),
    text_button("Next", "NEXT", "grey", [0, 200, 0, TOUCH_H], scale=0.36,
                pos=[1, -SIDE, 1, -16], anchor=[1, 1]),
], close=False)], theme=THEME)

# --------------------------------------------------------------------------- ITEM SHOP
# Gear for Miles, passes and products for Robux, in three tabs.
SHOP_TABS_Y = 14 + HEADER_H + 12  # 96
SHOP_GRID_Y = SHOP_TABS_Y + TOUCH_H + 12  # 196
SHOP_CARD_H = (FOOT_Y - 12 - SHOP_GRID_Y - 12) // 2  # 178


def shop_card(k):
    inner = SHOP_CARD_H - 20
    return {"type": "panel", "name": f"Item{k}", "colour": "panelAlt", "padding": 10,
            "size": [0, CARD_W, 0, SHOP_CARD_H],
            "children": [
                line("Name", 0, 28, "ink", ["BIGGER SUITCASE STORAGE", "NIGHT VISION GOGGLES"], scale=0.85),
                line("Short", 36, 26, "inkSoft", ["The Queue takes twice as long", "10 rack spots instead of 6"], scale=0.85),
                text_button("Buy", U, "green", [1, 0, 0, TOUCH_H], scale=0.36,
                            samples=["✈ 40,000", "R$ 399", "OWNED", "SOON"],
                            pos=[0, 0, 0, inner - TOUCH_H]),
            ]}


def tab(name, text):
    return text_button(name, text, "grey", [0, CARD_W, 0, TOUCH_H], scale=0.34)


# The controller builds the live, scrollable catalog from Config, including dynamic Robux prices.
item_shop = page("ItemShopHUD", [window("SHOP", [], close=True)], theme=THEME)

# --------------------------------------------------------------------------- INVENTORY
# What the player owns: gear goes in and out of the slots, run passes turn off and on.
INV_GRID_Y = 14 + HEADER_H + 10 + 32 + 12  # 138
INV_CARD_H = (FOOT_Y - 12 - INV_GRID_Y - 12) // 2  # 207


def inventory_card(k):
    inner = INV_CARD_H - 20
    return {"type": "panel", "name": f"Item{k}", "colour": "panelAlt", "padding": 10,
            "size": [0, CARD_W, 0, INV_CARD_H],
            "children": [
                line("Name", 0, 28, "ink", ["BIGGER SUITCASE STORAGE", "NIGHT VISION GOGGLES"], scale=0.85),
                line("Kind", 34, 26, "inkSoft", ["GEAR · +10% walking speed", "PASS · ALWAYS ON"], scale=0.85),
                line("State", 66, 25, "gold", ["● EQUIPPED", "○ OFF"], scale=0.9),
                text_button("Toggle", U, "green", [1, 0, 0, TOUCH_H], scale=0.36,
                            samples=["UNEQUIP", "TURN ON", "TURN OFF"],
                            pos=[0, 0, 0, inner - TOUCH_H]),
            ]}


inventory = page("InventoryHUD", [window("INVENTORY", [
    subtitle(["GEAR SLOTS 3/3 · TURN ANYTHING ON OR OFF BEFORE A RUN"]),
    grid("Cards", [inventory_card(k) for k in range(1, 7)], PAGE_COLS, CARD_W, INV_CARD_H, INV_GRID_Y),
    *footer(["PAGE 3/3 · 14 ITEMS"]),
], close=True)], theme=THEME)

# --------------------------------------------------------------------------- SECOND WIND
# The offer on the way down: a countdown, buy, or give up.
SW_W, SW_H = 640, 340
second_wind = page("SecondWindHUD", [window("YOU FAINTED", [
    {**label(U, [1, -2 * SIDE, 0, 32], "inkSoft", scale=0.75, name="Summary",
             pos=[0.5, 0, 0, 96], anchor=[0.5, 0]),
     "samples": ["Get back up right here, suitcases and all?"]},
    {**label(U, [0, 200, 0, 70], "gold", scale=0.95, name="Countdown",
             pos=[0.5, 0, 0, 136], anchor=[0.5, 0]), "samples": ["8"]},
    text_button("Buy", U, "gold", [0, 360, 0, TOUCH_H], scale=0.34,
                samples=["SECOND WIND · R$ 35"], pos=[0, SIDE, 1, -16], anchor=[0, 1]),
    text_button("GiveUp", "GIVE UP", "grey", [0, 200, 0, TOUCH_H], scale=0.34,
                pos=[1, -SIDE, 1, -16], anchor=[1, 1]),
], close=False, size=(SW_W, SW_H), header="red")], theme=THEME)
second_wind["displayOrder"] = 20

if __name__ == "__main__":
    out = ROOT / "specs"
    out.mkdir(exist_ok=True)
    for spec in (ghost_buyer, rack_full, item_shop, inventory, second_wind):
        path = out / f"{spec['name']}.json"
        path.write_text(json.dumps(spec, indent=2, ensure_ascii=False), encoding="utf-8")
        print(path)
