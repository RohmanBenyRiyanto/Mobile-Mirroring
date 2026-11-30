#!/usr/bin/env python3
"""Builds the DRAFT keymaps for popular mobile games (Resources/DefaultKeymaps/*.benzkeymap).

These are NOT measured. Positions are estimates of each game's default landscape HUD, written from memory of the stock layout,
so they can be a little off, and a game that changes its HUD or a player who moved the buttons will not match. Every profile
is named "(draft)" so that nobody mistakes it for the measured Magic Chess keymap. Fix a position with Keymap -> Edit Keymap,
or replace a draft with a measured one: open the game in a match, take a screenshot with adb, and measure like magic-chess-gogo.py.

Positions are fractions of the landscape picture (x to the right, y down). Radius and range are fractions of the shorter edge.
Mac virtual key codes: see KeyNames.swift. Package names marked "installed" were read from a real phone with `pm list packages`.
"""
import datetime, json, os, sys, uuid

KEY = {"A": 0, "S": 1, "D": 2, "F": 3, "H": 4, "G": 5, "Z": 6, "X": 7, "C": 8, "V": 9, "B": 11, "Q": 12, "W": 13, "E": 14, "R": 15,
       "T": 17, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "I": 34, "P": 35, "L": 37, "J": 38, "K": 40, "N": 45, "M": 46,
       "Space": 49, "Tab": 48, "`": 50, "Shift": 56}
STICK = (KEY["W"], KEY["A"], KEY["S"], KEY["D"])


def uid():
    return str(uuid.uuid4()).upper()


def at(x, y):
    return {"x": round(x, 4), "y": round(y, 4)}


def button(label, key, x, y, mode="tap"):
    return {"id": uid(), "label": label, "position": at(x, y), "action": {"button": {"key": KEY[key], "mode": mode}}}


def mouse(label, number, x, y, mode="tap"):
    return {"id": uid(), "label": label, "position": at(x, y), "action": {"mouseButton": {"button": number, "mode": mode}}}


def stick(label, x, y, radius=0.16):
    up, left, down, right = STICK
    return {"id": uid(), "label": label, "position": at(x, y),
            "action": {"joystick": {"up": up, "left": left, "down": down, "right": right, "radius": radius, "response": 0.0}}}


def look(label, key, x, y, sensitivity=3.0, radius=0.35):
    return {"id": uid(), "label": label, "position": at(x, y), "action": {"aim": {"toggleKey": KEY[key], "sensitivity": sensitivity, "radius": radius}}}


def skill(label, key, x, y, radius=0.17, reach=0.45, cast="onRelease"):
    return {"id": uid(), "label": label, "position": at(x, y),
            "action": {"skillShot": {"key": KEY[key], "cast": cast, "radius": radius, "range": reach, "hero": at(0.5, 0.5)}}}


def moba(attack, s1, s2, s3, extras):
    """The common MOBA scheme: WASD walks, left click attacks, Q E R aim the three skills with the mouse (released to cast)."""
    return [stick("Move", 0.14, 0.72), mouse("Basic attack", 0, *attack),
            skill("Skill 1", "Q", *s1), skill("Skill 2", "E", *s2), skill("Skill 3", "R", *s3)] + extras


def shooter(fire, scope, jump, crouch, reload, extras, prone=None):
    """The common shooter scheme: WASD walks, the mouse looks (toggle with `), left click fires, right click aims, Space jumps."""
    elements = [stick("Move", 0.15, 0.70), look("Look around", "`", 0.72, 0.45),
                mouse("Fire", 0, *fire, mode="hold"), mouse("Aim down sights", 1, *scope),
                button("Jump", "Space", *jump), button("Crouch", "C", *crouch), button("Reload", "R", *reload)]
    if prone:
        elements.append(button("Prone", "Z", *prone))
    return elements + extras


GAMES = [
    # installed on the test phone: com.mobile.legends
    dict(id="mobile-legends", name="Mobile Legends: Bang Bang (draft)", package="com.mobile.legends",
         elements=moba(attack=(0.855, 0.80), s1=(0.735, 0.84), s2=(0.765, 0.62), s3=(0.855, 0.54),
                       extras=[button("Battle spell", "F", 0.935, 0.52), button("Recall", "B", 0.655, 0.90)])),
    # installed on the test phone: com.levelinfinite.sgameGlobal
    dict(id="honor-of-kings", name="Honor of Kings (draft)", package="com.levelinfinite.sgameGlobal",
         elements=moba(attack=(0.875, 0.80), s1=(0.76, 0.86), s2=(0.78, 0.64), s3=(0.885, 0.55),
                       extras=[button("Summoner spell", "F", 0.665, 0.87), button("Recall", "B", 0.625, 0.74)])),
    # installed on the test phone: com.tencent.ig
    dict(id="pubg-mobile", name="PUBG Mobile (draft)", package="com.tencent.ig",
         elements=shooter(fire=(0.88, 0.62), scope=(0.82, 0.44), jump=(0.95, 0.76), crouch=(0.92, 0.86), reload=(0.76, 0.86),
                          prone=(0.86, 0.92),
                          extras=[button("Pick up / open", "F", 0.62, 0.60), button("Weapon 1", "1", 0.55, 0.93),
                                  button("Weapon 2", "2", 0.64, 0.93), button("Grenade", "G", 0.72, 0.93)])),
    dict(id="free-fire", name="Free Fire (draft)", package="com.dts.freefireth",
         elements=shooter(fire=(0.87, 0.62), scope=(0.78, 0.46), jump=(0.94, 0.78), crouch=(0.93, 0.90), reload=(0.76, 0.86),
                          extras=[button("Weapon 1", "1", 0.55, 0.93), button("Weapon 2", "2", 0.64, 0.93), button("Grenade", "G", 0.72, 0.93),
                                  button("Heal", "H", 0.40, 0.93)])),
    dict(id="free-fire-max", name="Free Fire MAX (draft)", package="com.dts.freefiremax",
         elements=shooter(fire=(0.87, 0.62), scope=(0.78, 0.46), jump=(0.94, 0.78), crouch=(0.93, 0.90), reload=(0.76, 0.86),
                          extras=[button("Weapon 1", "1", 0.55, 0.93), button("Weapon 2", "2", 0.64, 0.93), button("Grenade", "G", 0.72, 0.93),
                                  button("Heal", "H", 0.40, 0.93)])),
    dict(id="cod-mobile", name="Call of Duty: Mobile (draft)", package="com.activision.callofduty.shooter",
         elements=shooter(fire=(0.88, 0.58), scope=(0.80, 0.42), jump=(0.95, 0.78), crouch=(0.93, 0.88), reload=(0.76, 0.84),
                          extras=[button("Switch weapon", "X", 0.66, 0.90), button("Grenade", "G", 0.60, 0.74),
                                  button("Scorestreak", "V", 0.10, 0.40)])),
    # installed on the test phone: jp.konami.pesam. A football pad: left stick, four action buttons on the right.
    dict(id="efootball", name="eFootball (draft)", package="jp.konami.pesam",
         elements=[stick("Move", 0.14, 0.72), button("Pass", "J", 0.80, 0.72), button("Through pass", "K", 0.88, 0.58),
                   button("Shoot", "L", 0.95, 0.76), button("Cross / lob", "I", 0.87, 0.88), button("Sprint", "Shift", 0.70, 0.86, mode="hold")]),
    dict(id="genshin-impact", name="Genshin Impact (draft)", package="com.miHoYo.GenshinImpact",
         elements=[stick("Move", 0.14, 0.72), look("Look around", "`", 0.72, 0.45, sensitivity=4.0, radius=0.4),
                   mouse("Attack", 0, 0.88, 0.76), button("Elemental skill", "E", 0.77, 0.84), button("Elemental burst", "Q", 0.93, 0.56),
                   button("Jump", "Space", 0.94, 0.88), button("Sprint", "Shift", 0.80, 0.64, mode="hold"),
                   button("Character 1", "1", 0.97, 0.26), button("Character 2", "2", 0.97, 0.36), button("Character 3", "3", 0.97, 0.46),
                   button("Character 4", "4", 0.97, 0.56)]),
]


def build(game):
    keys = [k for e in game["elements"] for k in element_keys(e)]
    assert len(keys) == len(set(keys)), (game["id"], "a key is used twice")
    return {"format": "benzmirror.profile", "id": game["id"], "kind": "keymap", "version": 1, "name": game["name"],
            "modified": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "payload": {"package": game["package"], "elements": game["elements"]}}


def element_keys(element):
    action = next(iter(element["action"].values()))
    if "up" in action:
        return [action["up"], action["left"], action["down"], action["right"]]
    if "toggleKey" in action:
        return [action["toggleKey"]]
    return [action["key"]] if "key" in action else []


if __name__ == "__main__":
    folder = sys.argv[1] if len(sys.argv) > 1 else "Resources/DefaultKeymaps"
    for game in GAMES:
        with open(os.path.join(folder, game["id"] + ".benzkeymap"), "w") as handle:
            json.dump(build(game), handle, indent=2, sort_keys=True)
        print(game["id"], len(game["elements"]), "elements")
