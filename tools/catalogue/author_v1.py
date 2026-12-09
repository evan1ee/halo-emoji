#!/usr/bin/env python3
"""Authoring source of the Halo FX v1.0 catalogue recipes (docs/catalogue/HALO_FX_V1_EFFECTS.md, ADR-0027).

The 30 recipes are data (schema 3, version 1). This script writes them into
packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json: an id already in the file is replaced in place (tidal_wave and
energy_shield, redefined by ADR-0027); the others are appended in catalogue order. Run it with `python3 -I`; it touches
nothing else. Every number here ends up in a reviewed golden plan, so change a released recipe only under a new id.

Coordinates follow the recipe contract: `at`, `x`, `y` without `at` are screen fractions; with `at`, `x`/`y` are offsets in
design points; speeds are points per second; times are seconds. Times in layers are absolute; the timeline's acts and beats
name the same moments for sound, touch, passes and the poster frame.
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RECIPES = os.path.join(ROOT, "packages/ios/Sources/HaloFXLibrary/Resources/EffectRecipes.json")
CATALOGUE = os.path.join(ROOT, "spec/catalogue/v1.json")

TAU = round(2 * math.pi, 3)
UP = -math.pi / 2
H = 844  # design height in points (the phone stage); widths are 390.
W = 390

# Palettes.
GOLD, GOLD_LIGHT, WHITE = [1, 0.8, 0.3], [1, 0.93, 0.62], [1, 1, 1]
RED, CRIMSON, PINK, ROSE = [0.92, 0.12, 0.16], [0.72, 0.04, 0.12], [1, 0.45, 0.68], [0.96, 0.24, 0.4]
ORANGE, AMBER, YELLOW = [1, 0.52, 0.12], [1, 0.68, 0.22], [1, 0.86, 0.2]
CYAN, ICE, SKY, VIOLET = [0.4, 0.86, 1], [0.78, 0.94, 1], [0.55, 0.72, 1], [0.72, 0.5, 1]
SMOKE = [0.34, 0.33, 0.38, 0.55]
PARTY = [[1, 0.3, 0.38], [1, 0.8, 0.2], [0.3, 0.8, 1], [0.5, 0.9, 0.45], [0.85, 0.45, 1], [1, 0.55, 0.2]]


def r(x, n=3):
    return round(x, n)


def layer(kind, where, count, colors, delay, life, size, **kw):
    out = {"kind": kind, "layer": where, "count": count, "colors": colors, "delay": delay, "life": life, "size": size}
    out.update(kw)
    return out


def burst(kind, where, at, count, colors, delay, life, size, speed, angle=(0, TAU), **kw):
    return layer(kind, where, count, colors, delay, life, size, spawn="burst", at=list(at), speed=list(speed) if isinstance(speed, (list, tuple)) else speed,
                 angle=[r(angle[0]), r(angle[1])], **kw)


def emblem(name, at, size, color, delay, life, where="front", **kw):
    return layer("emblem", where, 1, [color], delay, life, size, emblem=name, fixed=True, spawn="burst", at=list(at), **kw)


def spring(to, k, c):
    """An underdamped spring of stiffness k and damping c (unit mass), in the engine's terms: `stiffness` is the angular
    frequency sqrt(k - c²/4) in radians per second and `damping` the decay rate c/2 per second (EffectScript.position)."""
    assert c * c < 4 * k, "underdamped"
    return {"to": list(to), "stiffness": r(math.sqrt(k - c * c / 4)), "damping": r(c / 2)}


def beat(name, offset=0):
    return {"at": name, "offset": offset} if offset else {"at": name}


def act(name, u=0):
    return {"act": name, "u": u} if u else {"act": name}


def sound(t, name, gain, **kw):
    out = {"t": t, "sound": name, "gain": gain}
    out.update(kw)
    return out


def touch(t, kind, **kw):
    out = {"t": t, "kind": kind}
    out.update(kw)
    return out


def recipe(id, name, category, summary, space, text, acts, beats, layers, audio, haptic, variation, poster, **kw):
    out = {
        "id": id, "schema": 3, "name": name, "version": 1, "category": category, "summary": summary, "loop": "once",
        "space": space, "text": text, "layers": layers, "cues": [], "haptics": [],
        "timeline": {"acts": [{"id": a, "start": s, "end": e} for a, s, e in acts]},
        "audio": {"tracks": audio}, "haptic": {"tracks": [{"events": haptic}]},
        "variation": variation, "quality": {"poster": poster},
        "requires": {"audio": "optional", "haptics": "optional"},
    }
    if beats:
        out["timeline"]["beats"] = [{"id": b, "t": t} for b, t in beats]
    out.update(kw)
    return out


def tap(layer_, sound_, haptic=0.5, limit=10, **kw):
    out = {"on": "tap", "layer": layer_, "sound": sound_, "haptic": haptic, "limit": limit}
    out.update(kw)
    return out


def ballistic_y(y0, v0, g, t):
    """Screen fraction reached after t seconds from y0 (fraction) at v0 (points/s, + down) under g (points/s², + down)."""
    return (y0 * H + v0 * t + 0.5 * g * t * t) / H


# ---------------------------------------------------------------------------------------------------------------- 1–5


def firework_burst():
    shell, shell2 = 0.8, 1.35
    return recipe(
        "firework_burst", "Fireworks", "celebration",
        "A shell climbs, bursts into a gold and rose peony with a second cyan shell beside it, crackles and drifts down as embers.",
        "outdoor", "fireworks",
        [("launch", 0, shell), ("burst", shell, 1.4), ("bloom", 1.4, 2.6), ("fade", 2.6, 3.9)],
        [("shell", shell), ("shell2", shell2), ("crackle", 1.95)],
        [
            layer("comet", "light", 1, [[1, 0.9, 0.7]], 0.04, 0.76, 3.2, fixed=True, x=0.5, y=0.96, vy=-1419, gravity=1892),
            layer("comet", "light", 1, [[0.8, 0.92, 1]], 0.72, 0.6, 2.6, fixed=True, x=0.74, y=0.96, vy=-1463, gravity=2439),
            burst("flash", "light", (0.5, 0.33), 1, [[1, 0.88, 0.65]], shell, 0.3, 190, 0, fixed=True),
            burst("spark", "light", (0.5, 0.33), 110, [GOLD, [1, 0.42, 0.6], [1, 0.97, 0.85]], [shell, shell + 0.03], [1.4, 2.1],
                  [1.6, 3], [170, 330], gravity=70, drag=1.0, trail=0.1, material="ember"),
            burst("star", "light", (0.5, 0.33), 16, [[1, 0.95, 0.8]], shell + 0.02, [1.2, 1.6], [5, 9], [60, 120], twinkle=True, drag=1.2),
            burst("flash", "light", (0.74, 0.44), 1, [[0.7, 0.85, 1]], shell2, 0.26, 130, 0, fixed=True),
            burst("spark", "light", (0.74, 0.44), 60, [CYAN, VIOLET, [0.9, 0.95, 1]], [shell2, shell2 + 0.03], [1.1, 1.6], [1.4, 2.6],
                  [120, 240], gravity=70, drag=1.0, trail=0.08, material="ember"),
            burst("spark", "light", (0.5, 0.42), 50, [WHITE, GOLD_LIGHT], [1.85, 2.5], [0.12, 0.3], [1.2, 2.2], [0, 20],
                  x=[-150, 150], y=[-110, 150], twinkle=True),
            burst("spark", "light", (0.5, 0.33), 30, [GOLD], [1.6, 2.2], [1.4, 1.9], [1, 1.8], [20, 50], (1.4, 1.75),
                  x=[-140, 140], y=[-60, 80], gravity=40, material="ember"),
            burst("smoke", "back", (0.5, 0.36), 7, [SMOKE], [1.0, 1.5], [2.2, 2.8], [50, 90], [5, 20], x=[-100, 100], y=[-40, 60],
                  material="billow"),
        ],
        [
            {"role": "buildup", "events": [sound(0, "launch", 0.55, pitch=[0.95, 1.05]), sound(0.05, "whistle", 0.35, pitch=[0.95, 1.1]),
                                           sound(0.7, "launch", 0.4, x=0.74, pitch=[1.05, 1.15])]},
            {"role": "impact", "events": [
                {"t": beat("shell"), "variants": [{"sound": "boom", "weight": 2}, {"sound": "bang"}], "gain": 0.95, "gainJitter": 0.1},
                sound(beat("shell2"), "boom", 0.65, x=0.74, pitch=[1.08, 1.2])]},
            {"role": "detail", "events": [sound(beat("crackle"), "crackle", 0.5), sound(beat("shell", 1.1), "sparklePing", 0.2)]},
        ],
        [touch(0, "impact", style="light", intensity=0.35), touch(beat("shell"), "impact", style="heavy"),
         touch(beat("shell2"), "impact", style="medium", intensity=0.55),
         touch(beat("crackle"), "pattern", intensity=0.35, every=0.08, count=6, sharpness=0.9)],
        {"profile": "celebration", "hue": 10},
        beat("shell", 0.4),
        backdrop={"opacity": 0.55, "color": [0.02, 0.03, 0.1], "holdEnd": 3.4},
        flashes=[{"t": shell, "color": [1, 0.85, 0.6], "strength": 0.12, "life": 0.35},
                 {"t": shell2, "color": [0.6, 0.8, 1], "strength": 0.08, "life": 0.3}],
        interaction=[tap(layer("spark", "light", 34, [GOLD, CYAN], 0, [0.7, 1.2], [1.4, 2.6], speed=[60, 220], gravity=60), "pop", 0.5, 8)],
    )


def celebration_burst():
    left, right = 0.18, 0.32

    def cannon(at, a, t):
        return burst("confetti", "front", at, 80, PARTY, [t, t + 0.06], [2.6, 3.6], [6, 11], [800, 1300], a, gravity=420, drag=2.2,
                     trail=[0, 2.99], spin=[-6, 6], flip=[1, 3], sway=[6, 14], swayRate=[2, 4], material="paper")

    return recipe(
        "celebration_burst", "Celebration", "celebration",
        "Two party poppers fire paper confetti, stars and streamers across the screen; balloons rise as it flutters down.",
        "studio", "balloons",
        [("pop", 0, 0.3), ("burst", 0.3, 1.2), ("flutter", 1.2, 3.4), ("settle", 3.4, 4.2)],
        [("left", left), ("right", right)],
        [
            burst("flash", "light", (0.06, 0.94), 1, [[1, 0.9, 0.7]], left, 0.2, 90, 0, fixed=True),
            burst("flash", "light", (0.94, 0.94), 1, [[1, 0.9, 0.7]], right, 0.2, 90, 0, fixed=True),
            cannon((0.06, 0.94), (-1.45, -0.75), left),
            cannon((0.94, 0.94), (-2.39, -1.69), right),
            burst("confetti", "front", (0.06, 0.94), 8, [GOLD], [left, left + 0.06], [2.6, 3.4], [9, 13], [800, 1200], (-1.4, -0.8),
                  gravity=380, drag=2.2, trail=13, spin=[-4, 4], flip=[0.5, 1.5], material="foil"),
            burst("confetti", "front", (0.94, 0.94), 8, [GOLD], [right, right + 0.06], [2.6, 3.4], [9, 13], [800, 1200], (-2.34, -1.74),
                  gravity=380, drag=2.2, trail=13, spin=[-4, 4], flip=[0.5, 1.5], material="foil"),
            layer("confetti", "front", 50, PARTY, [0.9, 1.8], [2.4, 3.2], [5, 9], x=[0, 1], y=[-0.05, -0.02], vx=[-30, 30], vy=[60, 120],
                  trail=[0, 1.99], spin=[-5, 5], flip=[1, 3], sway=[8, 16], swayRate=[2, 3.5], material="paper"),
            layer("star", "light", 20, [WHITE, GOLD_LIGHT], [0.5, 2.2], [0.5, 0.9], [4, 8], x=[0.1, 0.9], y=[0.15, 0.6], twinkle=True),
            layer("balloon", "front", 5, [[1, 0.3, 0.4], [0.3, 0.7, 1], [1, 0.8, 0.2], [0.6, 0.4, 1]], [0.7, 1.3], [3.0, 3.4], [26, 34],
                  x=[0.15, 0.85], y=[1.05, 1.12], vy=[-150, -110], sway=[8, 16], swayRate=[1, 2]),
        ],
        [
            {"role": "impact", "events": [sound(beat("left"), "pop", 0.85, x=0.06, pitch=[0.95, 1.08]),
                                          sound(beat("right"), "pop", 0.85, x=0.94, pitch=[1.0, 1.12])]},
            {"role": "ambient", "events": [sound(0.5, "applause", 0.35, envelope={"attack": 0.2, "release": 0.6})]},
            {"role": "detail", "events": [sound(1.0, "sparklePing", 0.25), sound(1.6, "sparklePing", 0.2, pitch=[1.1, 1.2])]},
        ],
        [touch(beat("left"), "impact", style="rigid", intensity=0.7), touch(beat("right"), "impact", style="rigid", intensity=0.7),
         touch(0.4, "rumble", intensity=0.25, duration=0.4), touch(1.0, "pattern", intensity=0.25, every=0.14, count=4, sharpness=0.5)],
        {"profile": "celebration", "hue": 12},
        {"act": "burst", "u": 0.6},
        interaction=[tap(layer("confetti", "front", 26, PARTY, 0, [1.2, 1.8], [5, 9], speed=[150, 380], gravity=380, drag=2,
                               trail=[0, 2.99], spin=[-5, 5], flip=[1, 3], material="paper"), "pop", 0.45, 10)],
    )


def firecracker_burst():
    pops = [0.36, 0.47, 0.55, 0.66, 0.74, 0.86, 0.95, 1.1, 1.25]
    finale = 1.45
    ys = [r(0.62 - i * 0.05) for i in range(len(pops))]
    layers = [layer("stroke", "front", 1, [[0.55, 0.12, 0.08]], 0, 1.9, 2, fixed=True, points=[[0.5, 0.14], [0.5, 0.64]], solid=True)]
    for i, (t, y) in enumerate(zip(pops, ys)):
        layers.append(burst("confetti", "front", (0.5, y), 2, [RED, [0.8, 0.06, 0.08]], 0, t, [7, 8], 0, x=[-9, 9], trail=2,
                            fixed=True, spin=[-0.3, 0.3]))
        layers.append(burst("spark", "light", (0.5, y), 16, [[1, 0.85, 0.4], [1, 0.5, 0.2], [1, 1, 0.8]], [t, t + 0.02], [0.2, 0.45],
                            [1.2, 2.4], [80, 260], gravity=200, drag=1.5, twinkle=True))
        if i % 3 == 0:
            layers.append(burst("flash", "light", (0.5, y), 1, [[1, 0.85, 0.5]], t, 0.14, 70, 0, fixed=True))
    layers += [
        burst("spark", "light", (0.5, 0.64), 1, [[1, 1, 0.85]], 0.22, 0.14, 2.6, 0, fixed=True, twinkle=True),
        burst("flash", "light", (0.5, 0.17), 1, [[1, 0.8, 0.45]], finale, 0.22, 140, 0, fixed=True),
        burst("spark", "light", (0.5, 0.17), 46, [[1, 0.85, 0.4], [1, 0.45, 0.15], WHITE], [finale, finale + 0.02], [0.35, 0.7],
              [1.4, 2.6], [140, 420], gravity=260, drag=1.4, material="ember"),
        burst("confetti", "front", (0.5, 0.42), 70, [RED, CRIMSON, GOLD], [0.36, 1.5], [1.4, 2.2], [3, 6], [80, 260], (-3.1, -0.05),
              x=[-10, 10], y=[-180, 180], gravity=420, drag=2, trail=[0, 1.99], spin=[-8, 8], flip=[2, 4], material="paper"),
        burst("smoke", "back", (0.5, 0.42), 10, [[0.42, 0.4, 0.42, 0.45]], [0.4, 1.6], [1.8, 2.6], [30, 55], [10, 30], (-2.2, -0.9),
              x=[-20, 20], y=[-170, 170], material="billow"),
    ]
    impacts = [{"t": beat(f"p{i}"), "variants": [{"sound": "pop", "weight": 2}, {"sound": "bang"}], "gain": 0.6, "gainJitter": 0.2,
                "pitch": [0.98, 1.18]} for i in range(len(pops))]
    return recipe(
        "firecracker_burst", "Firecrackers", "celebration",
        "A string of red crackers pops from the bottom up, each a flash and a spray of sparks and paper, to a final bang.",
        "outdoor", "firecrackers",
        [("fuse", 0, pops[0]), ("crackle", pops[0], finale), ("finale", finale, 1.8), ("smoke", 1.8, 3.6)],
        [(f"p{i}", t) for i, t in enumerate(pops)] + [("finale", finale)],
        layers,
        [
            {"role": "buildup", "events": [sound(0.08, "fizz", 0.35)]},
            {"role": "impact", "events": impacts + [sound(beat("finale"), "bang", 0.95)]},
            {"role": "detail", "events": [sound(beat("p2"), "crackle", 0.4)]},
        ],
        [touch(beat(f"p{i}"), "impact", style="rigid", intensity=0.55) for i in range(len(pops))]
        + [touch(beat("finale"), "impact", style="heavy")],
        {"profile": "fire"},
        beat("p5", 0.02),
        backdrop={"opacity": 0.35, "color": [0.12, 0.02, 0.02], "holdEnd": 3.0},
        shakes=[{"t": finale, "amplitude": 6, "life": 0.4}],
        interaction=[tap(layer("spark", "light", 14, [[1, 0.85, 0.4], [1, 0.5, 0.2]], 0, [0.2, 0.45], [1.2, 2.4], speed=[80, 240],
                               gravity=200, drag=1.5), "pop", 0.55, 12, sharpness=0.95)],
    )


def red_envelope_rain():
    opened = 0.9
    return recipe(
        "red_envelope_rain", "Red Envelope Rain", "celebration",
        "A red envelope rises to the centre, glints, and bursts into spinning gold coins; envelopes flutter down like rain.",
        "studio", "red_envelopes",
        [("arrive", 0, 0.7), ("open", 0.7, 1.0), ("rain", 1.0, 3.4), ("settle", 3.4, 4.2)],
        [("open", opened)],
        [
            burst("glow", "back", (0.5, 0.45), 1, [[1, 0.35, 0.2, 0.55]], 0.3, 1.6, 170, 0, fixed=True),
            emblem("envelope", (0.5, 0.75), 130, [0.86, 0.08, 0.1], 0, 1.3, spring=spring((0.5, 0.45), 60, 9),
                   beats=[0.85], material="foil", twinkle=True),
            burst("flash", "light", (0.5, 0.45), 1, [[1, 0.85, 0.5]], opened, 0.25, 150, 0, fixed=True),
            burst("confetti", "front", (0.5, 0.45), 36, [GOLD, [1, 0.9, 0.5]], [opened, opened + 0.05], [1.6, 2.4], [9, 13], [200, 420],
                  (-math.pi + 0.3, -0.3), gravity=520, drag=0.6, trail=6, flip=[1.5, 3], spin=[-3, 3], material="foil"),
            burst("spark", "light", (0.5, 0.45), 30, [GOLD_LIGHT, WHITE], [opened, opened + 0.03], [0.5, 0.9], [1.2, 2.2], [150, 320],
                  drag=1.6, twinkle=True),
            layer("emblem", "front", 14, [[0.86, 0.08, 0.1], [0.78, 0.05, 0.1], [0.95, 0.15, 0.12]], [1.0, 2.2], [2.4, 3.2], [34, 52],
                  emblem="envelope", x=[0.05, 0.95], y=[-0.1, -0.02], vx=[-20, 20], vy=[110, 170], spin=[0.2, 0.4], swayRate=[2, 3.2],
                  flip=[0.3, 0.7], wave=[12, 26, 1.2, 2]),
            layer("star", "light", 16, [GOLD_LIGHT], [1.0, 3.0], [0.4, 0.7], [5, 9], x=[0.1, 0.9], y=[0.1, 0.8], twinkle=True),
        ],
        [
            {"role": "buildup", "events": [sound(0, "swoosh", 0.35, pitch=[1.05, 1.15])]},
            {"role": "impact", "events": [sound(beat("open"), "gong", 0.7), sound(beat("open"), "pop", 0.5)]},
            {"role": "detail", "events": [sound(beat("open", 0.15), "clink", 0.35), sound(beat("open", 0.4), "clink", 0.3, pitch=[1.08, 1.18]),
                                          sound(beat("open", 0.75), "clink", 0.25, pitch=[1.15, 1.25])]},
            {"role": "ambient", "events": [sound(1.2, "windChime", 0.25)]},
        ],
        [touch(0.45, "impact", style="soft", intensity=0.45), touch(beat("open"), "impact", style="medium"),
         touch(beat("open", 0.2), "pattern", intensity=0.25, every=0.15, count=5, sharpness=0.8)],
        {"profile": "celebration", "hue": 6},
        beat("open", 0.25),
        interaction=[tap(layer("confetti", "front", 10, [GOLD], 0, [1.2, 1.6], [9, 12], speed=[150, 300], gravity=520, trail=6, flip=[1.5, 3],
                               material="foil"), "clink", 0.4, 10)],
    )


def victory_burst():
    raised = 0.75
    return recipe(
        "victory_burst", "Victory", "celebration",
        "A gold trophy springs up into a ring of light rays; on the drumroll's hit it flashes and showers confetti and stars.",
        "cathedral", "fireworks",
        [("rise", 0, raised), ("triumph", raised, 1.0), ("celebrate", 1.0, 3.2), ("glow", 3.2, 4.0)],
        [("raise", raised)],
        [
            burst("ray", "back", (0.5, 0.42), 1, [[1, 0.85, 0.4]], 0.6, 3.2, 320, 0, fixed=True, trail=14, spin=[0.25, 0.25]),
            burst("glow", "back", (0.5, 0.42), 1, [[1, 0.75, 0.3, 0.7]], 0.5, 3.3, 170, 0, fixed=True),
            emblem("trophy", (0.5, 0.82), 150, GOLD, 0, 3.8, spring=spring((0.5, 0.42), 70, 10),
                   beats=[raised], material="foil", twinkle=True),
            burst("flash", "light", (0.5, 0.42), 1, [[1, 0.9, 0.6]], raised, 0.3, 200, 0, fixed=True),
            burst("confetti", "front", (0.5, 0.42), 80, [GOLD, WHITE, [0.9, 0.15, 0.2], [0.2, 0.4, 0.9]], [raised, raised + 0.05], [2.2, 3.0],
                  [6, 10], [250, 520], (-2.8, -0.35), gravity=420, drag=1.0, trail=[0, 2.99], spin=[-6, 6], flip=[1, 3], material="paper"),
            burst("confetti", "front", (0.5, 0.42), 14, [GOLD], [raised, raised + 0.05], [2.2, 3.0], [10, 14], [220, 420], (-2.6, -0.5),
                  gravity=380, drag=1.0, trail=13, spin=[-4, 4], flip=[0.5, 1.5], material="foil"),
            burst("spark", "light", (0.5, 0.42), 40, [GOLD_LIGHT, WHITE], [raised, raised + 0.02], [0.6, 1.0], [1.4, 2.6], [180, 300],
                  drag=1.4, twinkle=True),
        ],
        [
            {"role": "buildup", "events": [sound(0, "drumroll", 0.5)]},
            {"role": "impact", "events": [sound(beat("raise"), "fanfare", 0.85), sound(beat("raise"), "cannon", 0.4)]},
            {"role": "ambient", "events": [sound(beat("raise", 0.15), "applause", 0.4, envelope={"attack": 0.2, "release": 0.8})]},
            {"role": "detail", "events": [sound(beat("raise", 0.6), "sparklePing", 0.25)]},
        ],
        [touch(0, "ramp", intensity=0.4, duration=0.7), touch(beat("raise"), "impact", style="heavy"),
         touch(beat("raise", 0.25), "pattern", intensity=0.25, every=0.12, count=4, sharpness=0.6)],
        {"profile": "celebration", "hue": 5},
        beat("raise", 0.35),
        vignettes=[{"t": raised, "color": [1, 0.75, 0.3], "strength": 0.25, "life": 2.6}],
        flashes=[{"t": raised, "color": [1, 0.85, 0.5], "strength": 0.15, "life": 0.35}],
        interaction=[tap(layer("confetti", "front", 20, [GOLD, WHITE], 0, [1.2, 1.8], [6, 9], speed=[150, 320], gravity=380, drag=1.4,
                               trail=[0, 2.99], spin=[-5, 5], flip=[1, 3], material="paper"), "sparklePing", 0.4, 10)],
    )


# ---------------------------------------------------------------------------------------------------------------- 6–10


def heart_explosion():
    boom = 1.0
    return recipe(
        "heart_explosion", "Heart Explosion", "love",
        "A heart beats twice, swells, and bursts into a shower of hearts and rose sparks that drift down.",
        "intimate", "heart",
        [("beat", 0, 0.6), ("swell", 0.6, boom), ("burst", boom, 1.4), ("shower", 1.4, 3.4), ("fade", 3.4, 4.0)],
        [("lub", 0.25), ("dub", 0.62), ("burst", boom)],
        [
            burst("glow", "back", (0.5, 0.45), 1, [[1, 0.35, 0.5, 0.7]], 0, 1.5, 170, 0, fixed=True, beats=[0.25, 0.62]),
            burst("heart", "front", (0.5, 0.45), 1, [RED], 0, 1.08, 110, 0, fixed=True, beats=[0.25, 0.62], twinkle=True),
            burst("flash", "light", (0.5, 0.45), 1, [[1, 0.6, 0.7]], boom, 0.3, 200, 0, fixed=True),
            burst("ring", "light", (0.5, 0.45), 2, [[1, 0.6, 0.75]], [boom, boom + 0.1], 0.7, [80, 140], 0),
            burst("heart", "front", (0.5, 0.45), 46, [RED, PINK, ROSE, [1, 0.7, 0.8]], [boom, boom + 0.04], [1.6, 2.6], [10, 22], [160, 420],
                  gravity=160, drag=1.2, spin=[0.2, 0.5], swayRate=[2, 4]),
            burst("confetti", "front", (0.5, 0.45), 40, [RED, PINK, ROSE], [boom, boom + 0.04], [1.8, 2.6], [6, 9], [120, 380],
                  gravity=260, drag=1.4, trail=9, spin=[-5, 5], flip=[1, 2.5]),
            burst("spark", "light", (0.5, 0.45), 50, [[1, 0.5, 0.7], [1, 0.85, 0.9]], [boom, boom + 0.02], [0.4, 0.8], [1.4, 2.6], [200, 460],
                  drag=1.6, twinkle=True),
        ],
        [
            {"role": "buildup", "events": [sound(beat("lub"), "heartbeat", 0.55), sound(beat("dub"), "heartbeat", 0.65, pitch=[1.02, 1.08])]},
            {"role": "impact", "events": [sound(beat("burst"), "pop", 0.8), sound(beat("burst", 0.02), "harp", 0.45)]},
            {"role": "detail", "events": [sound(beat("burst", 0.4), "sparklePing", 0.25)]},
        ],
        [touch(beat("lub"), "impact", style="soft", intensity=0.6), touch(beat("lub", 0.11), "impact", style="soft", intensity=0.35),
         touch(beat("dub"), "impact", style="soft", intensity=0.7), touch(beat("dub", 0.11), "impact", style="soft", intensity=0.4),
         touch(beat("burst"), "impact", style="medium"), touch(beat("burst", 0.05), "rumble", intensity=0.3, duration=0.3)],
        {"profile": "symbolic"},
        beat("burst", 0.3),
        passes=[{"pass": "shockwave", "at": [0.5, 0.45], "start": beat("burst"), "end": beat("burst", 0.6), "substitute": "rings",
                 "radius": {"curve": [[beat("burst"), 0], [beat("burst", 0.6), 300, "easeOut"]]},
                 "strength": {"curve": [[beat("burst"), 0.6], [beat("burst", 0.6), 0]]}}],
        interaction=[tap(layer("heart", "front", 8, [RED, PINK], 0, [1.0, 1.4], [8, 14], speed=[60, 180], gravity=120, drag=1.2), "kissPop", 0.4, 12)],
    )


def kiss_burst():
    smack1, smack2 = 0.5, 0.9
    return recipe(
        "kiss_burst", "Kiss", "love",
        "Red lips pucker twice and blow a burst of little kisses and hearts that float up and away.",
        "intimate", "flying_kisses",
        [("pucker", 0, smack1), ("kiss", smack1, 1.0), ("float", 1.0, 3.2), ("fade", 3.2, 3.9)],
        [("smack1", smack1), ("smack2", smack2)],
        [
            burst("glow", "back", (0.5, 0.48), 1, [[1, 0.4, 0.55, 0.55]], 0.1, 2.2, 150, 0, fixed=True),
            emblem("lips", (0.5, 0.48), 130, [0.9, 0.12, 0.3], 0, 2.2, beats=[smack1, smack2], twinkle=True),
            burst("emblem", "front", (0.5, 0.48), 8, [[0.9, 0.12, 0.3], [1, 0.3, 0.5]], [smack2, smack2 + 0.05], [1.4, 1.8], [26, 40],
                  [150, 280], emblem="lips", drag=1.0, gravity=-30, spin=[0.2, 0.35], swayRate=[3, 5]),
            burst("heart", "front", (0.5, 0.46), 18, [RED, PINK, ROSE], [smack1, 2.0], [1.6, 2.2], [8, 15], [40, 110], (-2.2, -0.9),
                  x=[-30, 30], gravity=-40, sway=[6, 14], swayRate=[2, 3], spin=[0.2, 0.4]),
            burst("spark", "light", (0.5, 0.48), 30, [[1, 0.6, 0.75], WHITE], [smack2, smack2 + 0.02], [0.4, 0.8], [1.2, 2.2], [120, 260],
                  drag=1.4, twinkle=True),
            layer("star", "light", 12, [[1, 0.8, 0.9]], [1.0, 3.0], [0.4, 0.7], [4, 7], x=[0.15, 0.85], y=[0.15, 0.7], twinkle=True),
        ],
        [
            {"role": "impact", "events": [sound(beat("smack1"), "kissPop", 0.7), sound(beat("smack2"), "kissPop", 0.8, pitch=[1.05, 1.12])]},
            {"role": "detail", "events": [sound(beat("smack2", 0.1), "harp", 0.35), sound(beat("smack2", 0.35), "kissPop", 0.3, pitch=[1.2, 1.3]),
                                          sound(beat("smack2", 0.55), "kissPop", 0.25, pitch=[1.3, 1.4])]},
            {"role": "ambient", "events": [sound(1.2, "padSwell", 0.25)]},
        ],
        [touch(beat("smack1"), "impact", style="light", intensity=0.5), touch(beat("smack2"), "impact", style="light", intensity=0.6),
         touch(beat("smack2", 0.35), "pattern", intensity=0.2, every=0.2, count=3, sharpness=0.4)],
        {"profile": "symbolic", "warmth": 0.06},
        beat("smack2", 0.3),
        interaction=[tap(layer("emblem", "front", 1, [[0.9, 0.12, 0.3]], 0, 1.2, [28, 36], emblem="lips", speed=[20, 60], angle=[-2, -1.1]),
                         "kissPop", 0.35, 12)],
    )


def warm_hug():
    meet = 1.2
    return recipe(
        "warm_hug", "Warm Hug", "love",
        "Two warm glows come in from the sides and wrap around each other; a soft heart beats where they meet, ringed by gold motes.",
        "intimate", "hug",
        [("reach", 0, meet), ("embrace", meet, 2.6), ("linger", 2.6, 3.8)],
        [("meet", meet), ("beat1", 1.55), ("beat2", 2.15)],
        [
            layer("glow", "back", 1, [[1, 0.62, 0.35, 0.8]], 0, 3.6, 150, fixed=True, x=0.15, y=0.5, vx=340, drag=2.5),
            layer("glow", "back", 1, [[1, 0.5, 0.45, 0.8]], 0, 3.6, 150, fixed=True, x=0.85, y=0.5, vx=-340, drag=2.5),
            layer("stroke", "light", 1, [[1, 0.75, 0.45]], 0.2, 2.6, 5, fixed=True,
                  points=[[0.1, 0.66], [0.18, 0.46], [0.32, 0.36], [0.5, 0.35], [0.62, 0.4]]),
            layer("stroke", "light", 1, [[1, 0.65, 0.55]], 0.3, 2.6, 5, fixed=True,
                  points=[[0.9, 0.34], [0.82, 0.54], [0.68, 0.64], [0.5, 0.65], [0.38, 0.6]]),
            burst("heart", "front", (0.5, 0.5), 1, [[1, 0.4, 0.45]], meet, 2.6, 64, 0, fixed=True, beats=[0.35, 0.95], twinkle=True),
            burst("spark", "light", (0.5, 0.5), 30, [GOLD_LIGHT, [1, 0.8, 0.6]], [meet, 2.4], [1.0, 1.6], [1.2, 2.2], [-10, 10],
                  orbit=True, radius=[60, 120], spinRate=[0.5, 0.9], twinkle=True),
            burst("star", "light", (0.5, 0.5), 10, [[1, 0.9, 0.7]], [meet, 3.0], [0.5, 0.8], [4, 7], 0, x=[-120, 120], y=[-120, 120],
                  twinkle=True),
        ],
        [
            {"role": "ambient", "events": [sound(0, "padSwell", 0.4, envelope={"attack": 0.5, "release": 1.0})]},
            {"role": "impact", "events": [sound(beat("meet"), "squeeze", 0.7)]},
            {"role": "detail", "events": [sound(beat("beat1"), "heartbeat", 0.35), sound(beat("beat2"), "heartbeat", 0.3),
                                          sound(2.6, "windChime", 0.18)]},
        ],
        [touch(0.2, "ramp", intensity=0.35, duration=1.0), touch(beat("meet"), "impact", style="soft", intensity=0.6),
         touch(beat("meet", 0.05), "rumble", intensity=0.25, duration=0.8),
         touch(beat("beat1"), "impact", style="soft", intensity=0.3), touch(beat("beat2"), "impact", style="soft", intensity=0.25)],
        {"profile": "symbolic", "warmth": 0.1},
        beat("meet", 0.5),
        vignettes=[{"t": meet, "color": [1, 0.6, 0.3], "strength": 0.25, "life": 2.4}],
        interaction=[{"on": "longPress", "layer": layer("spark", "light", 20, [GOLD_LIGHT], 0, [0.8, 1.2], [1.2, 2], speed=[20, 80]),
                      "sound": "squeeze", "haptic": 0.5, "sharpness": 0.2, "limit": 3}],
    )


def heartbreak():
    crack, split = 0.85, 0.92
    heart = (0.5, 0.45)
    return recipe(
        "heartbreak", "Heartbreak", "love",
        "A heart gives one last beat, cracks down the middle and falls apart in two halves; shards drop and the colour drains to blue.",
        "intimate", "heart_rain",
        [("whole", 0, crack), ("crack", crack, 1.0), ("fall", 1.0, 2.8), ("after", 2.8, 3.8)],
        [("last", 0.35), ("crack", crack), ("split", split)],
        [
            emblem("heartLeft", heart, 150, [0.9, 0.1, 0.22], 0, 1.0, beats=[0.35]),
            emblem("heartRight", heart, 150, [0.9, 0.1, 0.22], 0, 1.0, beats=[0.35]),
            emblem("heartLeft", heart, 150, [0.9, 0.1, 0.22], split, 2.4, entrance="none", speed=[70, 70], angle=[2.0, 2.0],
                   gravity=320, spin=[-0.5, -0.5], swayRate=[0.6, 0.6]),
            emblem("heartRight", heart, 150, [0.9, 0.1, 0.22], split, 2.4, entrance="none", speed=[70, 70], angle=[1.14, 1.14],
                   gravity=320, spin=[0.5, 0.5], swayRate=[0.6, 0.6]),
            burst("shard", "front", heart, 16, [[0.85, 0.1, 0.2], [0.6, 0.05, 0.12]], [split, split + 0.05], [0.8, 1.3], [4, 9], [60, 200],
                  (0.3, 2.8), gravity=600, spin=[-6, 6]),
            burst("flash", "light", heart, 1, [[1, 0.85, 0.85]], crack, 0.16, 110, 0, fixed=True),
            layer("drop", "front", 8, [[0.6, 0.75, 1, 0.8]], [1.4, 2.4], [0.8, 1.2], [3, 5], x=[0.35, 0.65], y=[0.3, 0.45], vy=[40, 80],
                  gravity=300),
        ],
        [
            {"role": "buildup", "events": [sound(beat("last"), "heartbeat", 0.5, pitch=[0.92, 0.98])]},
            {"role": "impact", "events": [sound(beat("crack"), "ice", 0.7), sound(beat("split"), "bassDrop", 0.45)]},
            {"role": "ambient", "events": [sound(1.2, "padSwell", 0.3, pitch=[0.72, 0.78]), sound(1.8, "rain", 0.18)]},
        ],
        [touch(beat("last"), "impact", style="soft", intensity=0.55), touch(beat("crack"), "impact", style="rigid", intensity=0.8),
         touch(beat("split"), "impact", style="heavy", intensity=0.6), touch(beat("split", 0.1), "rumble", intensity=0.2, duration=0.5)],
        {"profile": "symbolic"},  # warmth is a magnitude (0…0.15); a negative value was clamped to 0
        beat("split", 0.35),
        shapes=[{"shape": "branch", "from": [0.47, 0.34], "to": [0.53, 0.58], "generations": 1, "kinks": 7, "jitter": 0.35,
                 "spread": 0.3, "draw": "stroke", "delay": beat("crack"), "life": 0.5, "width": 3, "colors": [[1, 0.95, 0.95]],
                 "layer": "light"}],
        vignettes=[{"t": split, "color": [0.25, 0.35, 0.7], "strength": 0.35, "life": 2.8}],
    )


def love_support():
    beats_ = [0.9, 1.8, 2.7]
    return recipe(
        "love_support", "Love & Support", "love",
        "Two hands shaped into a heart rise gently, glow and pulse; small hearts float up from them, circled by gold light.",
        "intimate", "hug",
        [("rise", 0, 0.9), ("hold", 0.9, 3.0), ("fade", 3.0, 3.8)],
        [("b1", beats_[0]), ("b2", beats_[1]), ("b3", beats_[2])],
        [
            burst("glow", "back", (0.5, 0.48), 1, [[1, 0.6, 0.5, 0.6]], 0.2, 3.4, 200, 0, fixed=True, beats=beats_),
            emblem("heartHands", (0.5, 0.62), 150, [1, 0.78, 0.35], 0.1, 3.6, spring=spring((0.5, 0.48), 30, 7),
                   beats=[b - 0.1 for b in beats_], twinkle=True),
            burst("heart", "front", (0.5, 0.42), 22, [RED, PINK, [1, 0.6, 0.55]], [0.8, 2.8], [1.4, 2.0], [8, 16], [40, 90], (-2.0, -1.1),
                  x=[-30, 30], y=[-10, 10], gravity=-20, sway=[6, 14], swayRate=[2, 3], spin=[0.2, 0.4]),
        ] + [burst("ring", "light", (0.5, 0.48), 1, [[1, 0.75, 0.6]], b, 1.0, 120, 0, fixed=True) for b in beats_] + [
            burst("spark", "light", (0.5, 0.48), 24, [GOLD_LIGHT], [0.5, 2.5], [1.0, 1.6], [1.2, 2], [-10, 10], orbit=True,
                  radius=[90, 140], spinRate=[0.4, 0.8], twinkle=True),
        ],
        [
            {"role": "ambient", "events": [sound(0, "padSwell", 0.35, envelope={"attack": 0.4, "release": 1.0})]},
            {"role": "impact", "events": [sound(beat("b1"), "heartbeat", 0.4), sound(beat("b1", 0.1), "harp", 0.35)]},
            {"role": "detail", "events": [sound(beat("b2"), "heartbeat", 0.3), sound(2.2, "windChime", 0.2)]},
        ],
        [touch(0.1, "ramp", intensity=0.3, duration=0.8)] + [touch(beat(b), "impact", style="soft", intensity=0.4) for b in ("b1", "b2", "b3")],
        {"profile": "symbolic", "warmth": 0.1},
        beat("b1", 0.2),
        interaction=[tap(layer("heart", "front", 5, [PINK, RED], 0, [1.2, 1.6], [8, 12], speed=[30, 80], angle=[-2, -1.1], gravity=-30),
                         "kissPop", 0.3, 12)],
    )


# --------------------------------------------------------------------------------------------------------------- 11–15


def laugh_explosion():
    bursting = 1.4
    giggles = [0.5, 0.68, 0.86, 1.04, 1.22]
    return recipe(
        "laugh_explosion", "Laugh Explosion", "reaction",
        "A laughing face shakes with giggles, squirting happy tears, then bursts into a spray of little laughing faces and comic pops.",
        "studio", "lol",
        [("giggle", 0, bursting), ("burst", bursting, 1.8), ("tumble", 1.8, 3.4), ("fade", 3.4, 4.0)],
        [("giggle", giggles[0]), ("burst", bursting)],
        [
            emblem("laughingFace", (0.5, 0.45), 150, [1, 0.8, 0.2], 0, 1.75, beats=giggles + [bursting], sway=[5, 5], swayRate=[26, 26],
                   spin=[0.1, 0.1]),
            burst("drop", "front", (0.37, 0.43), 14, [[0.6, 0.85, 1]], [0.45, 1.5], [0.6, 0.9], [3, 5], [140, 240], (-2.9, -2.2), gravity=700),
            burst("drop", "front", (0.63, 0.43), 14, [[0.6, 0.85, 1]], [0.45, 1.5], [0.6, 0.9], [3, 5], [140, 240], (-0.95, -0.25), gravity=700),
            burst("burst", "front", (0.5, 0.45), 4, [YELLOW, [1, 0.6, 0.2], WHITE], [0.5, 1.5], [0.35, 0.5], [36, 56], 0, x=[-140, 140],
                  y=[-200, 180]),
            burst("emblem", "front", (0.5, 0.45), 10, [[1, 0.8, 0.2], [1, 0.75, 0.15]], [bursting, bursting + 0.05], [1.4, 2.0], [34, 52],
                  [180, 360], emblem="laughingFace", gravity=480, drag=0.8, spin=[0.25, 0.4], swayRate=[8, 12]),
            burst("confetti", "front", (0.5, 0.45), 40, [YELLOW, [1, 0.6, 0.2], WHITE], [bursting, bursting + 0.04], [1.4, 2.0], [4, 7],
                  [150, 380], gravity=400, drag=1.2, trail=[0, 1.99], spin=[-6, 6], flip=[1, 3]),
            burst("burst", "front", (0.5, 0.45), 1, [YELLOW], bursting, 0.45, 180, 0, fixed=True),
        ],
        [
            {"role": "buildup", "events": [sound(beat("giggle"), "laughChime", 0.6), sound(1.0, "laughChime", 0.5, pitch=[1.05, 1.15])]},
            {"role": "impact", "events": [sound(beat("burst"), "boing", 0.6), sound(beat("burst", 0.02), "pop", 0.6)]},
            {"role": "detail", "events": [sound(beat("burst", 0.3), "honk", 0.3), sound(beat("burst", 0.6), "laughChime", 0.35, pitch=[1.12, 1.24])]},
        ],
        [touch(beat("giggle"), "pattern", intensity=0.45, every=0.18, count=5, sharpness=0.6), touch(beat("burst"), "impact", style="medium")],
        {"profile": "standard"},
        beat("burst", 0.25),
        interaction=[tap(layer("emblem", "front", 1, [[1, 0.8, 0.2]], 0, [1.2, 1.5], [30, 40], emblem="laughingFace", speed=[60, 160],
                               gravity=400, spin=[0.2, 0.3], swayRate=[8, 10]), "laughChime", 0.4, 10)],
    )


def crying_rain():
    sobs = [0.6, 1.3, 2.0]
    return recipe(
        "crying_rain", "Crying Rain", "reaction",
        "A crying face sobs under a grey sky; tears stream down, rain starts to fall and ripples spread on the puddles below.",
        "outdoor", "rain",
        [("cloud", 0, 0.6), ("sob", 0.6, 2.2), ("downpour", 2.2, 3.6), ("after", 3.6, 4.2)],
        [("sob1", sobs[0]), ("sob2", sobs[1]), ("sob3", sobs[2])],
        [
            layer("smoke", "back", 6, [[0.3, 0.33, 0.4, 0.6]], [0.2, 0.8], [3.2, 3.8], [70, 110], x=[0.05, 0.95], y=[0.02, 0.12],
                  vx=[-8, 8], material="billow"),
            emblem("cryingFace", (0.5, 0.4), 140, [1, 0.8, 0.2], 0, 3.9, beats=sobs),
            burst("drop", "front", (0.42, 0.43), 24, [[0.55, 0.8, 1]], [0.5, 3.0], [0.8, 1.2], [3, 5], [20, 60], (1.4, 1.75), gravity=500),
            burst("drop", "front", (0.58, 0.43), 24, [[0.55, 0.8, 1]], [0.5, 3.0], [0.8, 1.2], [3, 5], [20, 60], (1.4, 1.75), gravity=500),
            layer("drop", "front", 90, [[0.65, 0.78, 0.95, 0.7]], [0.7, 3.4], [1.2, 1.6], [1.5, 2.5], x=[0, 1], y=[-0.05, 0],
                  vx=[-30, -10], vy=[520, 700]),
            layer("ring", "front", 14, [[0.7, 0.85, 1, 0.7]], [1.4, 3.6], [0.6, 0.9], [10, 24], x=[0.1, 0.9], y=[0.9, 0.97]),
        ],
        [
            {"role": "ambient", "events": [sound(0.6, "rain", 0.35, envelope={"attack": 0.8, "release": 0.6}, loop={"until": act("downpour", 1)})]},
            {"role": "detail", "events": [sound(0.2, "padSwell", 0.3, pitch=[0.78, 0.82]), sound(1.2, "lullaby", 0.2, pitch=[0.84, 0.88])]},
        ],
        [touch(beat(s), "impact", style="soft", intensity=0.35) for s in ("sob1", "sob2", "sob3")]
        + [touch(1.6, "pattern", intensity=0.15, every=0.2, count=6, sharpness=0.3)],
        {"profile": "weather"},
        beat("sob2", 0.2),
        vignettes=[{"t": 0.5, "color": [0.25, 0.35, 0.6], "strength": 0.3, "life": 3.4}],
        passes=[{"pass": "ripple", "at": [0.5, 0.93], "radius": 200, "strength": 0.3, "start": 1.4, "end": 3.8}],
    )


def rage_burst():
    blow = 1.5
    return recipe(
        "rage_burst", "Rage Burst", "reaction",
        "An angry face trembles as steam jets from its head and flames rise behind it, then it blows up in red sparks and smoke.",
        "studio", "fired_up",
        [("simmer", 0, 0.6), ("boil", 0.6, blow), ("blow", blow, 1.9), ("embers", 1.9, 3.4)],
        [("blow", blow)],
        [
            burst("flame", "front", (0.5, 0.62), 14, [ORANGE, RED, YELLOW], [0.6, 1.3], [0.8, 1.4], [26, 44], [10, 30], (UP, UP),
                  x=[-120, 120], y=[-10, 20], material="combustion"),
            emblem("angryFace", (0.5, 0.45), 140, [0.95, 0.3, 0.2], 0, 1.62, beats=[0.4, 0.8, 1.2], sway=[3, 3], swayRate=[38, 38]),
            burst("smoke", "front", (0.36, 0.3), 6, [[1, 1, 1, 0.7]], [0.4, 1.4], [0.6, 1.0], [16, 30], [60, 120], (-2.6, -2.0)),
            burst("smoke", "front", (0.64, 0.3), 6, [[1, 1, 1, 0.7]], [0.4, 1.4], [0.6, 1.0], [16, 30], [60, 120], (-1.1, -0.5)),
            burst("flash", "light", (0.5, 0.45), 1, [[1, 0.45, 0.3]], blow, 0.3, 220, 0, fixed=True),
            burst("spark", "light", (0.5, 0.45), 90, [RED, ORANGE, YELLOW], [blow, blow + 0.03], [0.6, 1.2], [1.6, 3], [220, 520],
                  gravity=200, drag=1.2, material="ember"),
            burst("burst", "front", (0.5, 0.45), 1, [[0.95, 0.2, 0.12]], blow, 0.4, 200, 0, fixed=True),
            burst("smoke", "back", (0.5, 0.45), 8, [[0.3, 0.2, 0.2, 0.6]], [blow, blow + 0.2], [1.6, 2.2], [40, 80], [60, 160],
                  material="billow"),
            layer("spark", "light", 40, [ORANGE, AMBER], [1.6, 3.0], [1.0, 1.6], [1.2, 2.2], x=[0.1, 0.9], y=[0.5, 1.0], vy=[-80, -30],
                  material="ember"),
        ],
        [
            {"role": "buildup", "events": [sound(0.3, "roar", 0.45, pitch=[0.9, 1.0]), sound(0.5, "steamHiss", 0.45)]},
            {"role": "ambient", "events": [sound(0.7, "fire", 0.35, envelope={"attack": 0.3, "release": 0.6}, loop={"until": act("embers", 0.5)})]},
            {"role": "impact", "events": [{"t": beat("blow"), "variants": [{"sound": "bang", "weight": 2}, {"sound": "boom"}], "gain": 0.95,
                                           "gainJitter": 0.1}]},
        ],
        [touch(0.2, "ramp", intensity=0.55, duration=1.2), touch(beat("blow"), "impact", style="heavy"),
         touch(beat("blow", 0.08), "rumble", intensity=0.45, duration=0.5)],
        {"profile": "fire"},
        beat("blow", 0.15),
        vignettes=[{"t": 0.2, "color": [0.9, 0.1, 0.05], "strength": 0.45, "life": 3.0}],
        shakes=[{"t": blow, "amplitude": 8, "life": 0.5}],
        passes=[{"pass": "shimmer", "at": [0.5, 0.55], "radius": 260, "strength": 0.5, "start": 0.5, "end": 2.8}],
    )


def mind_blown():
    blast = 1.05
    return recipe(
        "mind_blown", "Mind Blown", "reaction",
        "A bright thought pulses faster and faster as sparks spiral in, then blasts upward into a violet cloud and a swirling galaxy of stars.",
        "cathedral", "boom",
        [("charge", 0, blast), ("blast", blast, 1.6), ("galaxy", 1.6, 3.4), ("drift", 3.4, 4.0)],
        [("blast", blast)],
        [
            burst("orb", "front", (0.5, 0.45), 1, [[1, 0.65, 0.95]], 0, 1.1, 46, 0, fixed=True, trail=6, beats=[0.3, 0.55, 0.75, 0.9]),
            burst("spark", "light", (0.5, 0.45), 40, [CYAN, VIOLET], [0, 0.7], [0.6, 1.0], [1.2, 2.2], [-90, -60], orbit=True,
                  radius=[80, 130], spinRate=[3, 5], twinkle=True),
            burst("flash", "light", (0.5, 0.45), 1, [[0.9, 0.8, 1]], blast, 0.35, 240, 0, fixed=True),
            burst("spark", "light", (0.5, 0.45), 100, [VIOLET, [1, 0.5, 0.9], WHITE], [blast, blast + 0.03], [0.8, 1.5], [1.4, 2.8],
                  [240, 600], (-2.8, -0.35), gravity=120, drag=1.3),
            burst("smoke", "front", (0.5, 0.45), 10, [[0.45, 0.35, 0.6, 0.6]], [blast, blast + 0.1], [1.6, 2.4], [40, 80], [80, 200],
                  (-2.6, -0.55), drag=1.2, material="billow"),
            burst("ring", "light", (0.5, 0.45), 2, [[0.85, 0.7, 1]], [blast, blast + 0.1], 0.8, [120, 200], 0),
        ],
        [
            {"role": "buildup", "events": [sound(0, "vortex", 0.4, envelope={"attack": 0.6})]},
            {"role": "impact", "events": [{"t": beat("blast"), "variants": [{"sound": "boom", "weight": 2}, {"sound": "bang"}], "gain": 0.95,
                                           "gainJitter": 0.1}, sound(beat("blast"), "bassDrop", 0.5)]},
            {"role": "detail", "events": [sound(beat("blast", 0.35), "crystalChoir", 0.3), sound(beat("blast", 0.8), "sparklePing", 0.25)]},
        ],
        [touch(0, "ramp", intensity=0.5, duration=1.0), touch(beat("blast"), "impact", style="heavy"),
         touch(beat("blast", 0.08), "rumble", intensity=0.4, duration=0.5)],
        {"profile": "cosmic"},
        beat("blast", 0.35),
        shakes=[{"t": blast, "amplitude": 7, "life": 0.45}],
        flashes=[{"t": blast, "color": [0.85, 0.7, 1], "strength": 0.15, "life": 0.3}],
        fields=[{"layer": layer("star", "light", 40, [WHITE, [0.8, 0.7, 1], CYAN], [1.2, 1.8], [1.6, 2.4], [3, 6], x=[0.2, 0.8],
                                y=[0.2, 0.6], twinkle=True),
                 "vortices": [{"at": [0.5, 0.42], "strength": 160, "radius": 140, "inflow": -0.2}],
                 "curl": {"scale": 80, "strength": 30}}],
        passes=[{"pass": "swirl", "at": [0.5, 0.45], "radius": 180, "start": 0.2, "end": blast,
                 "strength": {"curve": [[0.2, 0], [blast, 0.8, "easeIn"]]}},
                {"pass": "shockwave", "at": [0.5, 0.45], "start": beat("blast"), "end": beat("blast", 0.7), "substitute": "rings",
                 "radius": {"curve": [[beat("blast"), 0], [beat("blast", 0.7), 340, "easeOut"]]},
                 "strength": {"curve": [[beat("blast"), 1], [beat("blast", 0.7), 0]]}}],
    )


def gratitude_burst():
    bow = 1.2
    return recipe(
        "gratitude_burst", "Gratitude", "reaction",
        "Praying hands rise into soft golden rays, bow once, and release a gentle burst of light and drifting petals.",
        "cathedral", "thank_you",
        [("rise", 0, 1.0), ("bow", 1.0, 1.5), ("bloom", 1.5, 3.2), ("rest", 3.2, 4.0)],
        [("bow", bow)],
        [
            burst("ray", "back", (0.5, 0.45), 1, [[1, 0.85, 0.5]], 0.3, 3.5, 320, 0, fixed=True, trail=16, spin=[0.15, 0.15]),
            burst("glow", "back", (0.5, 0.45), 1, [[1, 0.8, 0.45, 0.6]], 0.2, 3.6, 180, 0, fixed=True),
            emblem("prayingHands", (0.5, 0.62), 150, [1, 0.78, 0.4], 0, 3.8, spring=spring((0.5, 0.47), 28, 7),
                   beats=[bow], material="foil", twinkle=True),
            burst("star", "light", (0.5, 0.45), 24, [GOLD_LIGHT, WHITE], [bow, bow + 0.05], [1.0, 1.6], [5, 9], [80, 200], drag=1.4,
                  twinkle=True),
            burst("spark", "light", (0.5, 0.45), 40, [GOLD_LIGHT], [bow, bow + 0.03], [0.8, 1.3], [1.2, 2.2], [100, 260], drag=1.6),
            burst("confetti", "front", (0.5, 0.45), 30, [[1, 0.8, 0.7], [1, 0.65, 0.7], WHITE], [bow, bow + 0.2], [2.0, 2.6], [7, 11],
                  [60, 180], (-3.0, -0.1), gravity=60, drag=1.2, trail=3, wave=[8, 18, 1, 2], glide={"plate": "petal"}),
        ],
        [
            {"role": "ambient", "events": [sound(0, "padSwell", 0.3, envelope={"attack": 0.5})]},
            {"role": "detail", "events": [sound(0.2, "harp", 0.35), sound(2.0, "windChime", 0.25)]},
            {"role": "impact", "events": [sound(beat("bow"), "bell", 0.55)]},
        ],
        [touch(0.1, "ramp", intensity=0.3, duration=0.9), touch(beat("bow"), "impact", style="soft", intensity=0.5)],
        {"profile": "symbolic", "warmth": 0.1},
        beat("bow", 0.3),
    )


# --------------------------------------------------------------------------------------------------------------- 16–20


def bomb_explosion():
    boom = 1.6
    return recipe(
        "bomb_explosion", "Bomb Explosion", "power",
        "A bomb whistles down, lands and sizzles as its fuse burns and it starts to shake, then explodes in a fireball, shockwave, debris and a rolling cloud.",
        "outdoor", "boom",
        [("drop", 0, 0.6), ("fuse", 0.6, boom), ("blast", boom, 2.1), ("cloud", 2.1, 3.8)],
        [("land", 0.45), ("boom", boom)],
        [
            emblem("bomb", (0.5, 0.05), 130, [0.28, 0.28, 0.34], 0, 1.62, spring=spring((0.5, 0.5), 60, 8),
                   beats=[0.7, 1.0, 1.2, 1.35, 1.48], sway=[2, 2], swayRate=[30, 30]),
            burst("spark", "light", (0.5, 0.5), 40, [[1, 0.9, 0.4], [1, 0.6, 0.2]], [0.7, 1.58], [0.15, 0.35], [1, 2], [30, 120],
                  x=[32, 32], y=[-45, -45], gravity=200, twinkle=True),
            burst("flash", "light", (0.5, 0.5), 1, [[1, 0.85, 0.55]], boom, 0.35, 300, 0, fixed=True),
            burst("flame", "front", (0.5, 0.5), 18, [ORANGE, YELLOW, RED], [boom, boom + 0.1], [0.7, 1.2], [40, 70], [60, 180],
                  material="combustion"),
            burst("spark", "light", (0.5, 0.5), 110, [ORANGE, YELLOW, WHITE], [boom, boom + 0.03], [0.6, 1.3], [1.6, 3], [260, 640],
                  gravity=260, drag=1.1, material="ember"),
            burst("shard", "front", (0.5, 0.5), 24, [[0.25, 0.25, 0.28], [0.45, 0.4, 0.35]], [boom, boom + 0.03], [0.8, 1.4], [5, 10],
                  [200, 480], gravity=700, spin=[-8, 8]),
            burst("smoke", "front", (0.5, 0.5), 12, [[0.25, 0.24, 0.26, 0.75]], [boom + 0.1, boom + 0.3], [1.8, 2.4], [50, 95],
                  [40, 150], (-3.0, -0.1), drag=1.2, material="billow"),
        ],
        [
            {"role": "buildup", "events": [sound(0, "whistle", 0.35, pitch=[0.8, 0.9]), sound(beat("land"), "thunder", 0.25, pitch=[1.5, 1.6]),
                                           sound(0.7, "fizz", 0.4)]},
            {"role": "impact", "events": [sound(beat("boom"), "boom", 1.0), sound(beat("boom"), "bassDrop", 0.6)]},
            {"role": "ambient", "events": [sound(beat("boom", 0.1), "fire", 0.3, envelope={"release": 0.6}, loop={"until": act("cloud", 0.5)}),
                                           sound(beat("boom", 0.4), "crackle", 0.35)]},
        ],
        [touch(beat("land"), "impact", style="medium", intensity=0.45),
         touch(0.7, "pattern", intensity=0.25, every=0.15, count=6, sharpness=0.8),
         touch(beat("boom"), "impact", style="heavy"), touch(beat("boom", 0.08), "rumble", intensity=0.55, duration=0.7)],
        {"profile": "fire"},
        beat("boom", 0.2),
        flashes=[{"t": boom, "color": [1, 0.8, 0.5], "strength": 0.18, "life": 0.4}],
        shakes=[{"t": boom, "amplitude": 10, "life": 0.7}],
        shapes=[{"shape": "fragments", "at": [0.5, 0.5], "radius": 60, "cells": 40, "release": beat("boom"), "releaseSpan": 0.08,
                 "life": 1.4, "colors": [[0.3, 0.3, 0.34], [1, 0.55, 0.2]], "then": {"wind": [0, 40], "curl": {"scale": 70, "strength": 40}}}],
        passes=[{"pass": "shockwave", "at": [0.5, 0.5], "start": beat("boom"), "end": beat("boom", 0.8), "identity": True, "substitute": "rings",
                 "radius": {"curve": [[beat("boom"), 0], [beat("boom", 0.8), 380, "easeOut"]]},
                 "strength": {"curve": [[beat("boom"), 1], [beat("boom", 0.8), 0]]}}],
    )


def impact_explosion():
    hit = 0.45
    return recipe(
        "impact_explosion", "Impact Explosion", "power",
        "Something streaks in and hits dead centre: a comic-book starburst, speed lines, a shockwave, flying debris and a shaken screen.",
        "studio", "slap",
        [("incoming", 0, hit), ("hit", hit, 0.9), ("debris", 0.9, 2.2), ("dust", 2.2, 3.0)],
        [("hit", hit)],
        [
            layer("comet", "light", 1, [[1, 0.95, 0.8]], 0, hit, 4, fixed=True, x=-0.05, y=0.55, vx=475, vy=-187),
            burst("ray", "back", (0.5, 0.45), 1, [WHITE], hit, 0.5, 420, 0, fixed=True, trail=18),
            burst("burst", "front", (0.5, 0.45), 1, [[0.95, 0.18, 0.12]], hit, 0.7, 230, 0, fixed=True),
            burst("burst", "front", (0.5, 0.45), 1, [YELLOW], hit + 0.02, 0.62, 150, 0, fixed=True),
            burst("burst", "front", (0.5, 0.45), 1, [WHITE], hit + 0.04, 0.5, 70, 0, fixed=True),
            burst("ring", "light", (0.5, 0.45), 3, [WHITE, YELLOW], [hit, hit + 0.15], 0.6, [80, 200], 0),
            burst("spark", "light", (0.5, 0.45), 60, [WHITE, YELLOW], [hit, hit + 0.02], [0.3, 0.6], [1.4, 2.6], [300, 700], drag=2),
            burst("shard", "front", (0.5, 0.45), 30, [[0.5, 0.5, 0.55], YELLOW], [hit, hit + 0.03], [0.6, 1.1], [4, 9], [250, 600],
                  gravity=600, spin=[-8, 8]),
            burst("smoke", "back", (0.5, 0.45), 8, [[0.6, 0.55, 0.45, 0.5]], [hit + 0.05, hit + 0.2], [1.4, 2.0], [50, 80], [60, 140],
                  drag=1.4),
        ],
        [
            {"role": "buildup", "events": [sound(0, "swoosh", 0.5)]},
            {"role": "impact", "events": [{"t": beat("hit"), "variants": [{"sound": "bang", "weight": 2}, {"sound": "cannon"}], "gain": 1.0,
                                           "gainJitter": 0.08}, sound(beat("hit"), "bassDrop", 0.5)]},
            {"role": "detail", "events": [sound(beat("hit", 0.45), "crackle", 0.2)]},
        ],
        [touch(beat("hit"), "impact", style="heavy", intensity=1.0), touch(beat("hit", 0.06), "rumble", intensity=0.5, duration=0.4)],
        {"profile": "standard"},
        beat("hit", 0.08),
        flashes=[{"t": hit, "color": [1, 1, 0.95], "strength": 0.2, "life": 0.25}],
        shakes=[{"t": hit, "amplitude": 12, "life": 0.6}],
        passes=[{"pass": "shockwave", "at": [0.5, 0.45], "start": beat("hit"), "end": beat("hit", 0.5), "substitute": "rings",
                 "radius": {"curve": [[beat("hit"), 0], [beat("hit", 0.5), 360, "easeOut"]]},
                 "strength": {"curve": [[beat("hit"), 1], [beat("hit", 0.5), 0]]}}],
        interaction=[tap(layer("burst", "front", 1, [YELLOW], 0, 0.4, [50, 70]), "bang", 0.8, 6, sharpness=0.9, soundIntensity=0.6)],
    )


def lightning_strike():
    strike, second = 0.8, 1.65
    return recipe(
        "lightning_strike", "Lightning Strike", "power",
        "Storm clouds flicker, then a branched bolt strikes the ground with a blinding flash and sparks; thunder rolls, a second bolt hits and rain begins.",
        "outdoor", "lightning",
        [("gather", 0, strike), ("strike", strike, 1.2), ("thunder", 1.2, 2.2), ("rain", 2.2, 3.8)],
        [("flicker", 0.55), ("strike", strike), ("second", second)],
        [
            layer("smoke", "back", 8, [[0.2, 0.22, 0.3, 0.8]], [0, 0.3], [3.4, 3.9], [80, 130], x=[0, 1], y=[0, 0.15], vx=[-10, 10],
                  material="billow"),
            burst("spark", "light", (0.52, 0.86), 50, [WHITE, [0.7, 0.8, 1]], [strike, strike + 0.03], [0.4, 0.8], [1.4, 2.6], [120, 400],
                  (-3.0, -0.15), gravity=600),
            burst("glow", "back", (0.52, 0.88), 1, [[0.5, 0.6, 1, 0.8]], strike, 1.2, 160, 0, fixed=True),
            burst("ring", "light", (0.52, 0.88), 1, [[0.8, 0.85, 1]], strike, 0.6, 120, 0, fixed=True),
            burst("spark", "light", (0.8, 0.7), 24, [WHITE, [0.7, 0.8, 1]], [second, second + 0.03], [0.3, 0.6], [1.2, 2.2], [100, 300],
                  (-3.0, -0.15), gravity=600),
            layer("drop", "front", 80, [[0.7, 0.8, 1, 0.6]], [1.2, 3.6], [0.9, 1.2], [1.5, 2.5], x=[0, 1], y=[-0.05, 0], vx=[-60, -30],
                  vy=[700, 880]),
        ],
        [
            {"role": "impact", "events": [sound(beat("strike"), "zap", 0.9), sound(beat("second"), "zap", 0.6, x=0.8, pitch=[1.05, 1.15])]},
            {"role": "ambient", "events": [sound(beat("strike", 0.15), "thunder", 0.9), sound(beat("second", 0.1), "thunder", 0.6, pitch=[0.9, 1.0]),
                                           sound(1.3, "rain", 0.3, envelope={"attack": 0.6, "release": 0.5}, loop={"until": act("rain", 1)})]},
        ],
        [touch(beat("strike"), "impact", style="rigid", intensity=1.0), touch(beat("strike", 0.15), "rumble", intensity=0.5, duration=0.8),
         touch(beat("second"), "impact", style="medium", intensity=0.6)],
        {"profile": "weather"},
        beat("strike", 0.05),
        backdrop={"opacity": 0.6, "color": [0.03, 0.04, 0.1], "holdEnd": 3.6},
        flashes=[{"t": 0.55, "color": [0.8, 0.85, 1], "strength": 0.06, "life": 0.12},
                 {"t": strike, "color": [0.9, 0.93, 1], "strength": 0.2, "life": 0.35},
                 {"t": second, "color": [0.9, 0.93, 1], "strength": 0.12, "life": 0.25}],
        shakes=[{"t": strike, "amplitude": 7, "life": 0.5}],
        shapes=[{"shape": "branch", "from": [0.48, 0.06], "to": [0.52, 0.86], "generations": 3, "kinks": 10, "jitter": 0.3, "spread": 0.5,
                 "draw": "bolt", "delay": beat("strike"), "life": 0.45, "width": 4, "colors": [[0.9, 0.93, 1], [0.6, 0.7, 1]], "layer": "light"},
                {"shape": "branch", "from": [0.72, 0.1], "to": [0.8, 0.7], "generations": 2, "kinks": 8, "jitter": 0.3, "spread": 0.4,
                 "draw": "bolt", "delay": beat("second"), "life": 0.35, "width": 3, "colors": [[0.9, 0.93, 1]], "layer": "light"}],
    )


def inferno_burst():
    erupt = 1.3
    return recipe(
        "inferno_burst", "Inferno Burst", "power",
        "Flames catch along the bottom, climb into a roaring column and erupt into a fireball; embers rise and rain through the heat haze.",
        "outdoor", "fired_up",
        [("ignite", 0, 0.6), ("climb", 0.6, erupt), ("erupt", erupt, 1.8), ("embers", 1.8, 3.6)],
        [("erupt", erupt)],
        [
            layer("flame", "front", 30, [ORANGE, RED, YELLOW], [0, 1.2], [0.9, 1.5], [40, 80], x=[0.2, 0.8], y=[0.95, 1.0], vy=[-120, -60],
                  material="combustion"),
            burst("flame", "front", (0.5, 0.8), 24, [ORANGE, YELLOW, RED], [0.6, erupt], [0.8, 1.2], [50, 90], [140, 260], (-1.75, -1.4),
                  x=[-40, 40], material="combustion"),
            burst("flash", "light", (0.5, 0.45), 1, [[1, 0.65, 0.3]], erupt, 0.35, 260, 0, fixed=True),
            burst("flame", "front", (0.5, 0.45), 26, [ORANGE, YELLOW, RED], [erupt, erupt + 0.06], [0.7, 1.1], [40, 80], [120, 320],
                  drag=1.5, material="combustion"),
            burst("spark", "light", (0.5, 0.45), 120, [ORANGE, AMBER, YELLOW], [erupt, erupt + 0.05], [1.2, 2.2], [1.4, 2.6], [150, 450],
                  gravity=-60, drag=0.8, material="ember"),
            burst("smoke", "back", (0.5, 0.4), 12, [[0.3, 0.22, 0.2, 0.55]], [erupt, erupt + 0.4], [1.8, 2.4], [50, 90], [40, 120],
                  (-2.4, -0.7), material="billow"),
            layer("spark", "light", 60, [ORANGE, AMBER], [1.6, 3.2], [1.0, 1.6], [1.2, 2.2], x=[0, 1], y=[-0.05, 0], vy=[60, 140],
                  material="ember"),
        ],
        [
            {"role": "ambient", "events": [sound(0, "fire", 0.4, envelope={"attack": 0.4, "release": 0.6}, loop={"until": act("embers", 1)})]},
            {"role": "impact", "events": [sound(beat("erupt"), "roar", 0.7), sound(beat("erupt"), "boom", 0.6)]},
            {"role": "detail", "events": [sound(beat("erupt", 0.5), "crackle", 0.4)]},
        ],
        [touch(0, "ramp", intensity=0.4, duration=1.2), touch(beat("erupt"), "impact", style="heavy"),
         touch(beat("erupt", 0.08), "rumble", intensity=0.35, duration=0.6)],
        {"profile": "fire"},
        beat("erupt", 0.2),
        vignettes=[{"t": 0.3, "color": [1, 0.4, 0.1], "strength": 0.4, "life": 3.2}],
        shakes=[{"t": erupt, "amplitude": 6, "life": 0.5}],
        passes=[{"pass": "shimmer", "at": [0.5, 0.6], "radius": 300, "strength": 0.6, "start": 0.2, "end": 3.4}],
    )


def tidal_wave():
    crash = 1.4
    flat = [[x / 10, 0.8] for x in range(11)]
    crest = [[0.0, 0.78], [0.1, 0.74], [0.2, 0.68], [0.3, 0.6], [0.4, 0.5], [0.5, 0.4], [0.6, 0.34], [0.68, 0.36], [0.72, 0.44],
             [0.7, 0.5], [0.64, 0.5]]
    return recipe(
        "tidal_wave", "Tidal Wave", "power",
        "The sea swells at the bottom and rears into a curling wave that crashes across the screen in spray and foam, then recedes in ripples.",
        "outdoor", "ocean_wave",
        [("swell", 0, crash), ("crash", crash, 2.2), ("recede", 2.2, 3.8)],
        [("crash", crash)],
        [
            layer("ribbon", "back", 6, [[0.1, 0.35, 0.65], [0.2, 0.55, 0.85], [0.35, 0.7, 0.95]], [0, 0.5], [3.2, 3.8], [10, 18], fixed=True,
                  x=[0, 0.1], y=[0.62, 0.85], vx=[70, 110], wave=[12, 30, 0.8, 1.4]),
            layer("bubble", "front", 30, [[0.9, 0.97, 1]], [1.5, 3.0], [1.0, 1.6], [4, 9], x=[0.05, 0.95], y=[0.7, 0.9], vy=[-30, -10]),
            layer("ring", "front", 10, [[0.8, 0.92, 1, 0.7]], [2.0, 3.5], [0.6, 0.9], [12, 26], x=[0.1, 0.9], y=[0.85, 0.95]),
        ],
        [
            {"role": "ambient", "events": [sound(0, "breeze", 0.3, envelope={"attack": 0.6, "release": 0.8}, loop={"until": act("recede", 1)})]},
            {"role": "buildup", "events": [sound(0.9, "swoosh", 0.5, pitch=[0.8, 0.9])]},
            {"role": "impact", "events": [sound(beat("crash"), "splash", 0.9, pitch=[0.9, 1.0])]},
            {"role": "detail", "events": [sound(beat("crash", 0.4), "rain", 0.25), sound(beat("crash", 1.0), "bubblePop", 0.25)]},
        ],
        [touch(0.4, "ramp", intensity=0.45, duration=0.9), touch(beat("crash"), "impact", style="heavy"),
         touch(beat("crash", 0.08), "rumble", intensity=0.35, duration=0.6)],
        {"profile": "weather"},
        beat("crash", 0.15),
        vignettes=[{"t": 0, "color": [0.1, 0.3, 0.6], "strength": 0.3, "life": 3.6}],
        shakes=[{"t": crash, "amplitude": 5, "life": 0.5}],
        shapes=[{"shape": "morph", "points": flat, "target": crest, "delay": 0, "life": crash + 0.1, "width": 10,
                 "colors": [[0.75, 0.9, 1]], "layer": "light"}],
        fields=[{"layer": layer("drop", "front", 70, [[0.85, 0.95, 1], [0.6, 0.8, 1]], [crash - 0.05, crash + 0.2], [1.0, 1.4], [2.5, 5],
                                x=[0.05, 0.95], y=[0.6, 0.7], vx=[-60, 60], vy=[-420, -220], gravity=600),
                 "wind": [120, 0], "curl": {"scale": 60, "strength": 60}}],
        passes=[{"pass": "ripple", "at": [0.5, 0.75], "radius": 260, "strength": 0.5, "start": beat("crash"), "end": 3.8}],
        interaction=[tap(layer("drop", "front", 14, [[0.85, 0.95, 1]], 0, [0.6, 0.9], [2.5, 4], speed=[120, 260], angle=[-2.8, -0.35],
                               gravity=600), "splash", 0.5, 10, soundIntensity=0.5)],
    )


# --------------------------------------------------------------------------------------------------------------- 21–24


def tornado_chaos():
    fling = 2.6
    return recipe(
        "tornado_chaos", "Tornado", "elemental",
        "Wind picks up and twists dust into a spinning funnel; leaves and debris whirl around it until it flings them out and blows away.",
        "outdoor", "wind_gust",
        [("gust", 0, 0.8), ("twist", 0.8, fling), ("fling", fling, 3.2), ("calm", 3.2, 4.0)],
        [("fling", fling)],
        [
            burst("confetti", "front", (0.5, 0.55), 24, [[0.35, 0.6, 0.25], [0.6, 0.45, 0.2], [0.75, 0.6, 0.25]], [0.4, 2.4], [1.2, 1.8],
                  [8, 12], [10, 30], orbit=True, radius=[40, 140], spinRate=[4, 6], trail=4, spin=[-6, 6], flip=[1, 3]),
            burst("shard", "front", (0.5, 0.55), 12, [[0.45, 0.42, 0.4]], [0.6, 2.4], [1.0, 1.6], [4, 8], [10, 30], orbit=True,
                  radius=[50, 150], spinRate=[4.5, 6.5], spin=[-8, 8]),
            burst("confetti", "front", (0.5, 0.55), 24, [[0.35, 0.6, 0.25], [0.6, 0.45, 0.2]], [fling, fling + 0.1], [1.0, 1.4], [8, 12],
                  [200, 420], gravity=300, drag=0.8, trail=4, spin=[-8, 8], flip=[1, 3]),
        ],
        [
            {"role": "ambient", "events": [sound(0, "breeze", 0.45, envelope={"attack": 0.5, "release": 0.6}, loop={"until": act("fling", 1)})]},
            {"role": "buildup", "events": [sound(0.6, "vortex", 0.5)]},
            {"role": "detail", "events": [sound(1.5, "swoosh", 0.4), sound(beat("fling"), "swoosh", 0.5, pitch=[1.1, 1.2])]},
        ],
        [touch(0, "ramp", intensity=0.35, duration=1.2), touch(1.3, "rumble", intensity=0.35, duration=1.2),
         touch(beat("fling"), "impact", style="medium")],
        {"profile": "weather", "wind": 40},
        act("twist", 0.6),
        fields=[{"layer": layer("smoke", "back", 40, [[0.45, 0.4, 0.36, 0.55], [0.35, 0.32, 0.3, 0.5]], [0, 2.0], [1.6, 2.4], [24, 46],
                                x=[0.3, 0.7], y=[0.85, 0.98]),
                 "vortices": [{"at": [0.5, 0.6], "strength": 280, "radius": 70, "inflow": 0.3}], "wind": [0, -160]}],
        shapes=[{"shape": "helix", "from": [0.5, 0.92], "to": [0.5, 0.2], "turns": 5, "amplitude": 50, "delay": 0.6, "life": 2.4,
                 "width": 3, "colors": [[0.75, 0.72, 0.68], [0.55, 0.52, 0.5]], "layer": "back"}],
        passes=[{"pass": "swirl", "at": [0.5, 0.55], "radius": 220, "start": 0.2, "end": 3.2,
                 "strength": {"curve": [[0.2, 0], [1.4, 0.9, "easeInOut"], [3.2, 0, "easeIn"]]}}],
    )


def freeze_blast():
    blast = 0.5
    return recipe(
        "freeze_blast", "Freeze Blast", "elemental",
        "Cold gathers into a point and blasts outward in an icy ring of snowflakes and shards; frost creeps in from every edge.",
        "studio", "freeze",
        [("gather", 0, blast), ("blast", blast, 1.1), ("frost", 1.1, 3.4), ("still", 3.4, 4.0)],
        [("blast", blast)],
        [
            burst("glow", "back", (0.5, 0.45), 1, [[0.5, 0.85, 1, 0.7]], 0, 1.4, 120, 0, fixed=True),
            burst("spark", "light", (0.5, 0.45), 30, [ICE, CYAN], [0, 0.35], [0.4, 0.6], [1.2, 2], [-120, -80], orbit=True,
                  radius=[90, 130], spinRate=[2, 3], twinkle=True),
            burst("flash", "light", (0.5, 0.45), 1, [[0.85, 0.95, 1]], blast, 0.3, 220, 0, fixed=True),
            burst("ring", "light", (0.5, 0.45), 2, [ICE], [blast, blast + 0.1], 0.7, [160, 260], 0),
            burst("flake", "front", (0.5, 0.45), 40, [WHITE, ICE], [blast, blast + 0.04], [1.8, 2.6], [8, 16], [120, 360], drag=1.6,
                  spin=[-1.5, 1.5], twinkle=True),
            burst("shard", "light", (0.5, 0.45), 30, [ICE, CYAN, WHITE], [blast, blast + 0.03], [0.8, 1.4], [5, 12], [200, 480], drag=1.2,
                  spin=[-6, 6]),
            layer("star", "light", 16, [WHITE, ICE], [1.0, 3.2], [0.5, 0.8], [4, 7], x=[0.1, 0.9], y=[0.1, 0.9], twinkle=True),
        ],
        [
            {"role": "impact", "events": [sound(beat("blast"), "ice", 0.85)]},
            {"role": "detail", "events": [sound(0, "breeze", 0.25, pitch=[1.15, 1.25]), sound(beat("blast", 0.2), "crystalChoir", 0.35),
                                          sound(1.6, "windChime", 0.25)]},
        ],
        [touch(beat("blast"), "impact", style="rigid", intensity=0.9),
         touch(1.0, "pattern", intensity=0.2, every=0.12, count=5, sharpness=1.0)],
        {"profile": "weather"},
        beat("blast", 0.35),
        environment=[{"kind": "frost", "edges": ["left", "right", "top", "bottom"], "reach": 0.24, "density": 5, "delay": beat("blast", 0.1),
                      "life": 3.2, "colors": [ICE, WHITE]}],
        shapes=[{"shape": "ring", "at": [0.5, 0.45], "width": 6, "colors": [[0.7, 0.92, 1], [1, 1, 1]], "name": "ice",
                 "size": {"curve": [[beat("blast"), 0], [beat("blast", 0.5), 190, "outBack"], [3.2, 190], [3.8, 0, "easeIn"]]}}],
    )


def meteor_impact():
    hit = 1.1
    ground = (0.38, 0.84)
    vx, vy = -202, 660
    trail = [layer("flame", "front", 1, [ORANGE, YELLOW], d, hit - d, 34 - 3 * k, fixed=True, x=0.95, y=-0.02, vx=vx, vy=vy,
                   material="combustion") for k, d in enumerate([0.04, 0.08, 0.12, 0.16, 0.2, 0.24])]
    return recipe(
        "meteor_impact", "Meteor Impact", "elemental",
        "A burning meteor streaks down from the corner and slams into the ground: flash, shockwave, flying rock, a dust cloud and glowing embers.",
        "outdoor", "comet",
        [("fall", 0, hit), ("impact", hit, 1.6), ("dust", 1.6, 3.6)],
        [("impact", hit)],
        [
            layer("comet", "light", 1, [[1, 0.85, 0.6]], 0, hit, 6, fixed=True, x=0.95, y=-0.02, vx=vx, vy=vy),
            layer("glow", "front", 1, [[1, 0.55, 0.2, 0.9]], 0, hit, 50, fixed=True, x=0.95, y=-0.02, vx=vx, vy=vy),
        ] + trail + [
            burst("flash", "light", ground, 1, [[1, 0.8, 0.55]], hit, 0.35, 260, 0, fixed=True),
            burst("ring", "light", ground, 3, [[1, 0.75, 0.45]], [hit, hit + 0.15], 0.7, [100, 220], 0),
            burst("shard", "front", ground, 30, [[0.4, 0.33, 0.3], [0.6, 0.45, 0.3]], [hit, hit + 0.03], [0.8, 1.4], [5, 11], [200, 520],
                  (-2.9, -0.2), gravity=800, spin=[-8, 8]),
            burst("spark", "light", ground, 80, [ORANGE, YELLOW, WHITE], [hit, hit + 0.03], [0.6, 1.2], [1.4, 2.6], [200, 500], (-3.0, -0.1),
                  gravity=400, drag=1.0, material="ember"),
            burst("smoke", "back", ground, 12, [[0.45, 0.38, 0.32, 0.6]], [hit + 0.05, hit + 0.3], [1.8, 2.4], [50, 90], [40, 160],
                  (-3.0, -0.1), drag=1.2, material="billow"),
            burst("glow", "back", ground, 1, [[1, 0.45, 0.15, 0.8]], hit, 2.2, 120, 0, fixed=True),
        ],
        [
            {"role": "buildup", "events": [sound(0, "swoosh", 0.6, pitch=[0.8, 0.9]), sound(0.2, "fire", 0.25)]},
            {"role": "impact", "events": [sound(beat("impact"), "boom", 1.0), sound(beat("impact"), "bassDrop", 0.6)]},
            {"role": "detail", "events": [sound(beat("impact", 0.4), "crackle", 0.35)]},
        ],
        [touch(0, "ramp", intensity=0.4, duration=1.0), touch(beat("impact"), "impact", style="heavy"),
         touch(beat("impact", 0.08), "rumble", intensity=0.5, duration=0.8)],
        {"profile": "cosmic"},
        beat("impact", 0.2),
        flashes=[{"t": hit, "color": [1, 0.8, 0.55], "strength": 0.2, "life": 0.35}],
        shakes=[{"t": hit, "amplitude": 12, "life": 0.8}],
        passes=[{"pass": "shockwave", "at": list(ground), "start": beat("impact"), "end": beat("impact", 0.8), "substitute": "rings",
                 "radius": {"curve": [[beat("impact"), 0], [beat("impact", 0.8), 400, "easeOut"]]},
                 "strength": {"curve": [[beat("impact"), 1], [beat("impact", 0.8), 0]]}}],
    )


def energy_shield():
    hits = [(1.2, -0.6), (1.7, 3.4), (2.2, 1.9)]
    center = (0.5, 0.5)
    layers = [
        burst("hex", "front", center, 30, [[0.4, 0.85, 1, 0.55], [0.6, 0.92, 1, 0.45]], [0.2, 0.7], [2.6, 3.0], [12, 18], 0, orbit=True,
              radius=[60, 150], spinRate=[-0.15, 0.15]),
        emblem("shield", center, 110, [0.3, 0.6, 1], 0, 3.8, beats=[t for t, _ in hits], material="foil", twinkle=True),
        burst("spark", "light", center, 24, [[0.4, 0.85, 1], [0.85, 0.97, 1]], [0.6, 3.0], [0.5, 0.9], [1.2, 2.2], [-4, 4], orbit=True,
              radius=[140, 158], spinRate=[-0.9, 0.9], twinkle=True),
    ]
    for t, a in hits:
        at = (r(0.5 + math.cos(a) * 150 / W), r(0.5 + math.sin(a) * 150 / H))
        layers.append(burst("flash", "light", at, 1, [[0.7, 0.95, 1]], t, 0.2, 60, 0, fixed=True))
        layers.append(burst("spark", "light", at, 14, [CYAN, WHITE], [t, t + 0.02], [0.3, 0.5], [1.2, 2.2], [120, 260], (a - 0.9, a + 0.9),
                            drag=1.6))
    return recipe(
        "energy_shield", "Energy Shield", "elemental",
        "A shield emblem raises a dome of hexagonal light; three hits flare and scatter off its edge before it powers down.",
        "studio", "shield_up",
        [("raise", 0, 0.6), ("hold", 0.6, 3.2), ("drop", 3.2, 3.8)],
        [(f"hit{i}", t) for i, (t, _) in enumerate(hits)],
        layers,
        [
            {"role": "buildup", "events": [sound(0, "zap", 0.5)]},
            {"role": "ambient", "events": [sound(act("hold"), "shimmer", 0.3, loop={"until": act("hold", 1)}, envelope={"release": 0.3})]},
            {"role": "impact", "events": [sound(beat(f"hit{i}"), "zap", 0.55, pitch=[0.95 + 0.05 * i, 1.05 + 0.05 * i]) for i in range(3)]},
            {"role": "detail", "events": [sound(act("drop"), "padSwell", 0.25, pitch=[0.8, 0.85])]},
        ],
        [touch(0, "impact", style="rigid")] + [touch(beat(f"hit{i}"), "impact", style="rigid", intensity=0.6) for i in range(3)]
        + [touch(act("drop"), "impact", style="soft", intensity=0.4)],
        {"profile": "cosmic"},
        beat("hit0", 0.05),
        shapes=[{"shape": "ring", "at": list(center), "width": 5, "colors": [[0.3, 0.8, 1], [0.7, 0.95, 1]], "name": "shield", "identity": True,
                 "size": {"curve": [[act("raise"), 0], [act("raise", 1), 150, "outBack"], [act("drop"), 150], [act("drop", 1), 0, "easeIn"]]}}],
        passes=[{"pass": "ripple", "at": list(center), "radius": {"ref": "shield"}, "strength": 0.5, "end": act("drop", 1)}],
        interaction=[{"on": "tap", "layer": layer("ring", "light", 2, [[0.5, 0.9, 1]], 0, 0.5, [20, 40]), "sound": "zap", "soundIntensity": 0.5,
                      "haptic": 0.6, "sharpness": 0.9, "limit": 12},
                     {"on": "longPress", "layer": layer("spark", "light", 30, [[0.5, 0.9, 1]], 0, [0.6, 1.1], [1.5, 3], speed=[40, 200]),
                      "sound": "padSwell", "haptic": 0.7, "sharpness": 0.4, "limit": 3}],
    )


# --------------------------------------------------------------------------------------------------------------- 25–30


def rocket_launch():
    lift, pad_y, g = 0.95, 0.84, -420
    rocket = (0.5, pad_y)
    exhaust = []
    for k in range(12):
        t = r(lift + k * 0.17)
        dt = t - lift
        y = r(ballistic_y(pad_y, 0, g, dt), 4)
        if y < -0.1:
            break
        exhaust.append(burst("flame", "front", (0.5, y), 3, [ORANGE, YELLOW, [1, 0.95, 0.8]], [t, t + 0.05], [0.22, 0.32], [18, 30],
                             [abs(g * dt) * 0.95, abs(g * dt)], (UP, UP), x=[-6, 6], y=[42, 48], gravity=g, material="combustion"))
    return recipe(
        "rocket_launch", "Rocket Launch", "wealth",
        "A rocket shudders on the pad in billowing smoke, ignites and climbs away on a flame trail as stars streak past.",
        "outdoor", "phoenix",
        [("countdown", 0, lift), ("liftoff", lift, 1.6), ("climb", 1.6, 3.2), ("space", 3.2, 4.0)],
        [("ignite", 0.8), ("liftoff", lift)],
        [
            burst("smoke", "back", (0.5, 0.9), 14, [[0.85, 0.85, 0.88, 0.7], [0.6, 0.6, 0.65, 0.6]], [0.5, 1.6], [1.8, 2.6], [40, 80],
                  [40, 160], (-3.1, -0.05), x=[-60, 60], material="billow"),
            emblem("rocket", rocket, 92, [0.88, 0.9, 0.96], 0, 1.0, sway=[1.5, 1.5], swayRate=[40, 40], spin=[0.02, 0.02]),
            emblem("rocket", rocket, 92, [0.88, 0.9, 0.96], lift, 2.4, entrance="none", gravity=g),
            burst("spark", "light", (0.5, 0.9), 50, [ORANGE, YELLOW], [0.8, 1.2], [0.4, 0.8], [1.2, 2.2], [100, 300], (-3.0, -0.1),
                  material="ember"),
        ] + exhaust + [
            layer("spark", "light", 40, [WHITE, [0.8, 0.9, 1]], [1.6, 3.2], [0.4, 0.7], [1, 1.6], x=[0, 1], y=[-0.1, 0.6], vy=[500, 800],
                  trail=0.15),
            layer("star", "light", 10, [WHITE], [2.6, 3.4], [0.5, 0.8], [4, 7], x=[0.2, 0.8], y=[0.05, 0.3], twinkle=True),
        ],
        [
            {"role": "buildup", "events": [sound(0.2, "steamHiss", 0.35)]},
            {"role": "impact", "events": [sound(beat("liftoff"), "launch", 0.9, pitch=[0.8, 0.9])]},
            {"role": "ambient", "events": [sound(1.0, "fire", 0.35, envelope={"attack": 0.2, "release": 0.8}, loop={"until": act("climb", 0.8)}),
                                           sound(1.8, "swoosh", 0.4)]},
        ],
        [touch(0.3, "rumble", intensity=0.25, duration=0.6), touch(beat("liftoff"), "impact", style="heavy"),
         touch(beat("liftoff", 0.05), "ramp", intensity=0.5, duration=1.2)],
        {"profile": "standard"},
        beat("liftoff", 0.6),
        flashes=[{"t": lift, "color": [1, 0.8, 0.5], "strength": 0.1, "life": 0.3}],
        shakes=[{"t": lift, "amplitude": 5, "life": 1.2}],
    )


def royal_crown():
    land = 1.1
    return recipe(
        "royal_crown", "Royal Crown", "wealth",
        "A gold crown descends into place against regal purple, its jewels glinting; it lands to a fanfare and a shower of gold.",
        "cathedral", "crown_royalty",
        [("descend", 0, land), ("crowned", land, 1.6), ("glitter", 1.6, 3.4), ("rest", 3.4, 4.0)],
        [("land", land)],
        [
            burst("ray", "back", (0.5, 0.42), 1, [[1, 0.82, 0.4]], 0.4, 3.4, 300, 0, fixed=True, trail=12, spin=[0.2, 0.2]),
            emblem("crown", (0.5, -0.1), 170, GOLD, 0, 3.8, spring=spring((0.5, 0.42), 45, 7.5), beats=[land],
                   material="foil", twinkle=True),
            burst("star", "light", (0.5, 0.42), 8, [WHITE, GOLD_LIGHT], [1.0, 3.0], [0.4, 0.6], [8, 12], 0, x=[-60, 60], y=[-30, 10],
                  twinkle=True),
            burst("confetti", "front", (0.5, 0.42), 20, [GOLD], [land, land + 0.05], [1.8, 2.4], [9, 13], [150, 320], gravity=300, drag=1.5,
                  trail=13, spin=[-4, 4], flip=[0.5, 1.5], material="foil"),
            burst("spark", "light", (0.5, 0.42), 40, [GOLD_LIGHT, WHITE], [land, land + 0.02], [0.6, 1.0], [1.2, 2.2], [150, 300], drag=1.5,
                  twinkle=True),
            layer("confetti", "front", 60, [GOLD, GOLD_LIGHT], [1.2, 3.0], [2.0, 2.6], [3, 5], x=[0, 1], y=[-0.05, 0], vy=[60, 120],
                  trail=1, flip=[1, 3], material="foil"),
        ],
        [
            {"role": "buildup", "events": [sound(0.2, "harp", 0.3)]},
            {"role": "impact", "events": [sound(beat("land"), "fanfare", 0.8), sound(beat("land"), "bell", 0.4)]},
            {"role": "detail", "events": [sound(beat("land", 0.3), "shimmer", 0.3)]},
        ],
        [touch(beat("land"), "impact", style="medium", intensity=0.8),
         touch(beat("land", 0.3), "pattern", intensity=0.2, every=0.18, count=4, sharpness=0.7)],
        {"profile": "celebration", "hue": 6},
        beat("land", 0.3),
        vignettes=[{"t": 0, "color": [0.45, 0.15, 0.6], "strength": 0.35, "life": 3.8}],
        interaction=[tap(layer("star", "light", 6, [GOLD_LIGHT], 0, [0.5, 0.8], [6, 10], speed=[40, 120], twinkle=True), "sparklePing", 0.3, 12)],
    )


def money_rain():
    note = [[0.35, 0.72, 0.42], [0.5, 0.82, 0.5], [0.28, 0.62, 0.36]]
    return recipe(
        "money_rain", "Money Rain", "wealth",
        "Money guns at the top corners spray banknotes that flutter down with spinning gold coins and a ringing till.",
        "studio", "red_envelopes",
        [("spray", 0, 1.2), ("rain", 1.2, 3.2), ("settle", 3.2, 4.0)],
        [("first", 0.2)],
        [
            burst("confetti", "front", (0.15, 0.0), 40, note, [0.2, 1.2], [2.0, 2.8], [16, 22], [300, 600], (0.6, 1.4), gravity=260, drag=2.4,
                  trail=7, spin=[-3, 3], flip=[0.8, 2], sway=[6, 14], swayRate=[2, 3], material="paper"),
            burst("confetti", "front", (0.85, 0.0), 40, note, [0.3, 1.3], [2.0, 2.8], [16, 22], [300, 600], (1.74, 2.54), gravity=260,
                  drag=2.4, trail=7, spin=[-3, 3], flip=[0.8, 2], sway=[6, 14], swayRate=[2, 3], material="paper"),
            layer("confetti", "front", 50, note, [0.6, 2.6], [2.4, 3.2], [16, 24], x=[0, 1], y=[-0.12, -0.02], vx=[-20, 20], vy=[80, 150],
                  trail=7, wave=[14, 30, 1, 1.8], glide={"plate": "leaf"}, material="paper"),
            layer("confetti", "front", 40, [GOLD, [1, 0.88, 0.45]], [0.8, 2.6], [1.6, 2.2], [9, 13], x=[0, 1], y=[-0.08, -0.02],
                  vy=[200, 360], gravity=400, trail=6, flip=[2, 4], material="foil"),
            layer("star", "light", 20, [GOLD_LIGHT], [0.6, 3.0], [0.4, 0.7], [4, 8], x=[0.05, 0.95], y=[0.1, 0.9], twinkle=True),
        ],
        [
            {"role": "ambient", "events": [sound(0.4, "flutter", 0.35)]},
            {"role": "impact", "events": [sound(beat("first"), "pop", 0.5, x=0.15), sound(0.3, "pop", 0.45, x=0.85, pitch=[1.05, 1.1])]},
            {"role": "detail", "events": [sound(t, "clink", g, pitch=[1.0 + 0.04 * i, 1.12 + 0.04 * i])
                                          for i, (t, g) in enumerate([(0.9, 0.35), (1.3, 0.3), (1.8, 0.3), (2.4, 0.25)])]
                                         + [sound(1.0, "shimmer", 0.25)]},
        ],
        [touch(beat("first"), "impact", style="light", intensity=0.5),
         touch(0.8, "pattern", intensity=0.25, every=0.2, count=8, sharpness=0.7)],
        {"profile": "celebration"},
        act("rain", 0.3),
        interaction=[tap(layer("confetti", "front", 8, note, 0, [1.4, 2.0], [16, 22], speed=[80, 200], angle=[-2.6, -0.5], gravity=200,
                               drag=2, trail=7, spin=[-3, 3], flip=[0.8, 2], material="paper"), "clink", 0.35, 10)],
    )


def diamond_glory():
    shine = 1.0
    rainbow = [[1, 0.5, 0.5], [1, 0.85, 0.4], [0.5, 1, 0.6], [0.45, 0.8, 1], [0.75, 0.55, 1]]
    return recipe(
        "diamond_glory", "Diamond Glory", "wealth",
        "A diamond turns slowly in a fan of white light, flashes a prism of colour off its facets and scatters rainbow glints.",
        "cathedral", "crystal_aura",
        [("reveal", 0, shine), ("shine", shine, 1.5), ("prism", 1.5, 3.4), ("rest", 3.4, 4.0)],
        [("shine", shine)],
        [
            burst("ray", "back", (0.5, 0.46), 1, [[0.85, 0.95, 1]], 0.2, 3.6, 340, 0, fixed=True, trail=10, spin=[0.3, 0.3]),
            layer("bokeh", "light", 10, rainbow, [0.4, 2.4], [1.4, 2.0], [20, 40], x=[0.1, 0.9], y=[0.1, 0.9]),
            emblem("diamond", (0.5, 0.46), 150, [0.6, 0.9, 1], 0, 3.8, beats=[shine], material="foil", twinkle=True, flip=[0.35, 0.35]),
            burst("flash", "light", (0.5, 0.46), 1, [[0.9, 0.97, 1]], shine, 0.25, 160, 0, fixed=True),
            burst("spark", "light", (0.5, 0.46), 50, rainbow, [shine, shine + 0.03], [0.6, 1.1], [1.4, 2.6], [150, 350], drag=1.5, twinkle=True),
            layer("star", "light", 30, rainbow + [WHITE], [0.6, 3.2], [0.4, 0.7], [5, 10], x=[0.2, 0.8], y=[0.25, 0.7], twinkle=True),
        ],
        [
            {"role": "ambient", "events": [sound(0.2, "crystalChoir", 0.4)]},
            {"role": "impact", "events": [sound(beat("shine"), "sparklePing", 0.6)]},
            {"role": "detail", "events": [sound(beat("shine", 0.2), "shimmer", 0.3), sound(2.2, "windChime", 0.2)]},
        ],
        [touch(beat("shine"), "impact", style="rigid", intensity=0.6),
         touch(beat("shine", 0.3), "pattern", intensity=0.15, every=0.2, count=4, sharpness=1.0)],
        {"profile": "symbolic", "hue": 15},
        beat("shine", 0.2),
        passes=[{"pass": "lens", "at": [0.5, 0.46], "radius": 160, "strength": 0.35, "start": 0.3, "end": 3.6}],
        interaction=[tap(layer("star", "light", 6, rainbow, 0, [0.4, 0.7], [5, 9], speed=[40, 140], twinkle=True), "sparklePing", 0.3, 12)],
    )


def rose_gift():
    bloom = 1.2
    return recipe(
        "rose_gift", "Rose Gift", "wealth",
        "A red rose rises and sways gently in a soft pink glow; it opens a little, and petals drift down around it.",
        "intimate", "rose_petals",
        [("rise", 0, bloom), ("bloom", bloom, 1.6), ("petals", 1.6, 3.4), ("rest", 3.4, 4.0)],
        [("bloom", bloom)],
        [
            burst("glow", "back", (0.5, 0.46), 1, [[1, 0.45, 0.6, 0.6]], 0.2, 3.6, 190, 0, fixed=True, beats=[bloom]),
            emblem("rose", (0.5, 0.7), 160, [0.86, 0.1, 0.2], 0.1, 3.8, spring=spring((0.5, 0.46), 26, 6),
                   beats=[bloom - 0.1], spin=[0.06, 0.06], swayRate=[1.5, 1.5]),
            layer("confetti", "front", 36, [RED, CRIMSON, [1, 0.45, 0.55]], [0.6, 3.0], [2.6, 3.4], [9, 14], x=[0, 1], y=[-0.08, 0],
                  vy=[50, 90], trail=3, wave=[10, 24, 0.8, 1.6], glide={"plate": "petal"}),
            burst("heart", "front", (0.5, 0.4), 10, [PINK, RED], [bloom, bloom + 0.3], [1.4, 1.8], [8, 14], [60, 140], (-2.2, -0.9),
                  gravity=-30, spin=[0.2, 0.4], swayRate=[2, 3]),
            burst("star", "light", (0.5, 0.4), 12, [[1, 0.85, 0.9], WHITE], [bloom, bloom + 0.4], [0.5, 0.8], [4, 8], [30, 90], twinkle=True),
        ],
        [
            {"role": "ambient", "events": [sound(0.1, "padSwell", 0.3, envelope={"attack": 0.5})]},
            {"role": "detail", "events": [sound(0.2, "harp", 0.4), sound(beat("bloom", 0.05), "sparklePing", 0.3)]},
            {"role": "impact", "events": [sound(beat("bloom"), "lullaby", 0.3)]},
        ],
        [touch(0.1, "ramp", intensity=0.3, duration=0.9), touch(beat("bloom"), "impact", style="soft", intensity=0.5)],
        {"profile": "symbolic", "warmth": 0.08},
        beat("bloom", 0.3),
        interaction=[tap(layer("confetti", "front", 6, [RED, CRIMSON], 0, [1.6, 2.2], [9, 13], speed=[40, 120], gravity=60, drag=1.2, trail=3,
                               spin=[-3, 3], flip=[0.5, 1.5]), "harp", 0.3, 10, soundIntensity=0.3)],
    )


def frost_explosion():
    burst_t = 0.95
    return recipe(
        "frost_explosion", "Frost Explosion", "wealth",
        "A snowflake crystal grows and glitters, then shatters into a blizzard of flakes that drift down as frost lines the edges.",
        "outdoor", "snow",
        [("grow", 0, burst_t), ("shatter", burst_t, 1.5), ("blizzard", 1.5, 3.4), ("settle", 3.4, 4.2)],
        [("shatter", burst_t)],
        [
            burst("flake", "front", (0.5, 0.45), 1, [WHITE], 0, 1.0, 60, 0, fixed=True, beats=[0.5, 0.8], twinkle=True, spin=[0.6, 0.6]),
            burst("spark", "light", (0.5, 0.45), 30, [ICE, CYAN], [0, 0.7], [0.4, 0.7], [1.2, 2], [-120, -80], orbit=True,
                  radius=[90, 140], spinRate=[2, 3], twinkle=True),
            burst("flash", "light", (0.5, 0.45), 1, [[0.85, 0.95, 1]], burst_t, 0.3, 240, 0, fixed=True),
            burst("ring", "light", (0.5, 0.45), 2, [ICE], [burst_t, burst_t + 0.1], 0.7, [140, 240], 0),
            burst("flake", "front", (0.5, 0.45), 60, [WHITE, ICE], [burst_t, burst_t + 0.04], [2.2, 3.0], [6, 14], [150, 420], drag=1.8,
                  spin=[-1.5, 1.5], trail=[0, 2.99], twinkle=True),
            burst("flake", "front", (0.5, 0.45), 12, [WHITE], [burst_t, burst_t + 0.04], [1.6, 2.2], [20, 34], [80, 200], drag=1.5,
                  material="defocus"),
            burst("shard", "light", (0.5, 0.45), 24, [ICE, WHITE], [burst_t, burst_t + 0.03], [0.8, 1.3], [5, 11], [200, 460], drag=1.2,
                  spin=[-6, 6]),
            layer("flake", "front", 50, [WHITE, ICE], [1.4, 3.2], [2.2, 2.8], [3, 7], x=[0, 1], y=[-0.05, 0], vx=[-20, 20], vy=[50, 100],
                  sway=[6, 14], swayRate=[1, 2], trail=[0, 2.99]),
        ],
        [
            {"role": "buildup", "events": [sound(0.2, "crystalChoir", 0.3)]},
            {"role": "impact", "events": [sound(beat("shatter"), "ice", 0.85)]},
            {"role": "ambient", "events": [sound(1.2, "breeze", 0.35, envelope={"attack": 0.5, "release": 0.6}, loop={"until": act("blizzard", 1)}),
                                           sound(1.6, "windChime", 0.25)]},
        ],
        [touch(0.1, "ramp", intensity=0.3, duration=0.8), touch(beat("shatter"), "impact", style="rigid", intensity=0.9),
         touch(1.3, "pattern", intensity=0.15, every=0.15, count=5, sharpness=1.0)],
        {"profile": "weather"},
        beat("shatter", 0.3),
        environment=[{"kind": "frost", "edges": ["left", "right", "top", "bottom"], "reach": 0.22, "density": 4,
                      "delay": beat("shatter", 0.1), "life": 3.0, "colors": [ICE, WHITE]}],
        passes=[{"pass": "shimmer", "at": [0.5, 0.45], "radius": 260, "strength": 0.3, "start": burst_t, "end": 2.4}],
    )


ORDER = [
    firework_burst, celebration_burst, firecracker_burst, red_envelope_rain, victory_burst,
    heart_explosion, kiss_burst, warm_hug, heartbreak, love_support,
    laugh_explosion, crying_rain, rage_burst, mind_blown, gratitude_burst,
    bomb_explosion, impact_explosion, lightning_strike, inferno_burst, tidal_wave,
    tornado_chaos, freeze_blast, meteor_impact, energy_shield,
    rocket_launch, royal_crown, money_rain, diamond_glory, rose_gift, frost_explosion,
]


def build():
    recipes = [f() for f in ORDER]
    catalogue = json.load(open(CATALOGUE))
    ids = [e["id"] for e in catalogue["effects"]]
    assert [x["id"] for x in recipes] == ids, "recipes follow the catalogue order"
    for entry, x in zip(catalogue["effects"], recipes):
        assert (x["name"], x["category"]) == (entry["name"], entry["category"]), x["id"]
    return recipes


def main():
    recipes = build()
    data = json.load(open(RECIPES))
    by_id = {x["id"]: x for x in recipes}
    out, seen = [], set()
    for existing in data["recipes"]:
        if existing["id"] in by_id:
            out.append(by_id[existing["id"]])
            seen.add(existing["id"])
        else:
            out.append(existing)
    out += [x for x in recipes if x["id"] not in seen]
    data["recipes"] = out
    with open(RECIPES, "w") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"{len(recipes)} v1.0 recipes written ({len(seen)} replaced in place); {len(out)} recipes in the file")


if __name__ == "__main__":
    main()
