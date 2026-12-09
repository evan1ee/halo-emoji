"""Source of the emblem geometry (capability `shape.emblem`, docs/catalogue/HALO_FX_V1_EFFECTS.md §4).

Each emblem is a stack of filled parts in a 200 × 200 box (centre 100, 100; y down), drawn in order. A part's role
says how a renderer colours it: `base` is the particle's colour (with the renderer's material shading), `shade` and
`light` are darker and lighter versions of it, `ink` is the dark feature colour, `accent` is the part's own colour.
Paths are absolute SVG commands M, L, Q, C and Z.

Run: python3 -I tools/emblems/emblems.py  →  writes tools/emblems/emblems.json and the Swift table
packages/ios/Sources/HaloFX/Engine/EffectEmblem+Geometry.swift. Original designs (AGENTS rule 9).
"""
import json, math, os

K = 0.5523  # cubic approximation of a quarter circle

def circle(cx, cy, r, ry=None):
    ry = r if ry is None else ry
    return (f"M {cx + r} {cy} C {cx + r} {cy + ry * K} {cx + r * K} {cy + ry} {cx} {cy + ry} "
            f"C {cx - r * K} {cy + ry} {cx - r} {cy + ry * K} {cx - r} {cy} "
            f"C {cx - r} {cy - ry * K} {cx - r * K} {cy - ry} {cx} {cy - ry} "
            f"C {cx + r * K} {cy - ry} {cx + r} {cy - ry * K} {cx + r} {cy} Z")

def star(cx, cy, r, inner=0.45, points=5):
    pts = []
    for k in range(points * 2):
        a = -math.pi / 2 + k * math.pi / points
        rr = r if k % 2 == 0 else r * inner
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return "M " + " L ".join(f"{x:.2f} {y:.2f}" for x, y in pts) + " Z"

def mirror(d):
    """The same path reflected about x = 100."""
    out, toks, expect_x = [], d.split(), True
    for t in toks:
        if t in "MLQCZ":
            out.append(t); expect_x = True; continue
        v = float(t)
        out.append(f"{200 - v:g}" if expect_x else f"{v:g}")
        expect_x = not expect_x
    return " ".join(out)

def part(role, d, color=None):
    p = {"role": role, "d": " ".join(d.split())}
    if color: p["color"] = color
    return p

GOLD = [1.0, 0.78, 0.22]
RED = [0.9, 0.12, 0.16]
SKIN = [1.0, 0.78, 0.6]
YELLOW = [1.0, 0.82, 0.25]
BLUE_TEAR = [0.45, 0.76, 1.0]
WHITE = [1.0, 1.0, 1.0]

face_shade = ("M 170 100 C 170 139 139 170 100 170 C 70 170 44 151 34 124 "
              "C 50 146 76 158 106 156 C 140 152 166 132 170 100 Z")

E = {}

E["trophy"] = {"preview": GOLD, "parts": [
    part("base", "M 52 60 C 22 58 22 96 64 104 L 62 94 C 38 88 38 68 54 70 Z"),
    part("shade", "M 148 60 C 178 58 178 96 136 104 L 138 94 C 162 88 162 68 146 70 Z"),
    part("base", "M 52 40 L 148 40 C 148 100 128 122 100 124 C 72 122 52 100 52 40 Z"),
    part("shade", "M 118 40 L 148 40 C 148 100 128 122 100 124 C 116 110 122 80 118 40 Z"),
    part("light", "M 64 48 L 74 48 C 74 84 82 100 92 112 C 76 104 64 86 64 48 Z"),
    part("light", "M 46 32 L 154 32 L 154 44 L 46 44 Z"),
    part("accent", star(100, 74, 15), [1.0, 0.95, 0.7]),
    part("shade", "M 92 122 L 108 122 L 106 148 L 94 148 Z"),
    part("base", "M 82 146 L 118 146 L 118 156 L 82 156 Z"),
    part("base", "M 68 158 L 132 158 L 136 176 L 64 176 Z"),
    part("shade", "M 62 172 L 138 172 L 140 184 L 60 184 Z"),
]}

E["crown"] = {"preview": GOLD, "parts": [
    part("base", "M 42 132 L 34 66 L 64 100 L 80 52 L 100 92 L 120 52 L 136 100 L 166 66 L 158 132 Z"),
    part("shade", "M 100 92 L 120 52 L 136 100 L 166 66 L 158 132 L 100 132 Z"),
    part("light", circle(34, 62, 7)), part("light", circle(80, 48, 7)), part("light", circle(120, 48, 7)),
    part("light", circle(166, 62, 7)), part("light", circle(100, 88, 6)),
    part("base", "M 42 128 L 158 128 L 158 158 L 42 158 Z"),
    part("shade", "M 42 150 L 158 150 L 158 158 L 42 158 Z"),
    part("light", "M 42 128 L 158 128 L 158 133 L 42 133 Z"),
    part("accent", circle(100, 143, 9), [0.88, 0.08, 0.2]),
    part("accent", circle(66, 143, 6), [0.2, 0.42, 0.95]),
    part("accent", circle(134, 143, 6), [0.2, 0.42, 0.95]),
    part("light", circle(97, 140, 2.5)),
]}

E["rose"] = {"preview": [0.86, 0.1, 0.22], "parts": [
    part("accent", "M 96 112 L 104 112 L 105 192 L 95 192 Z", [0.18, 0.5, 0.24]),
    part("accent", "M 98 150 C 72 130 50 138 44 152 C 62 166 84 164 98 150 Z", [0.24, 0.62, 0.3]),
    part("accent", "M 102 168 C 128 150 152 156 158 170 C 140 182 118 180 102 168 Z", [0.2, 0.56, 0.27]),
    part("shade", "M 58 72 C 52 40 84 26 100 40 C 116 26 148 40 142 72 C 142 100 122 116 100 116 C 78 116 58 100 58 72 Z"),
    part("base", "M 66 66 C 66 46 88 40 100 50 C 112 40 134 46 134 66 C 134 88 118 100 100 100 C 82 100 66 88 66 66 Z"),
    part("shade", "M 82 60 C 82 46 118 46 118 60 C 118 76 108 84 100 84 C 92 84 82 76 82 60 Z"),
    part("light", "M 88 60 C 90 50 112 50 112 62 C 112 70 104 74 100 72 C 106 66 104 58 98 58 "
                  "C 92 58 90 64 92 68 C 88 66 87 63 88 60 Z"),
    part("base", "M 48 82 C 62 104 82 112 100 112 C 118 112 138 104 152 82 C 154 112 130 134 100 134 "
                 "C 70 134 46 112 48 82 Z"),
    part("light", "M 56 92 C 66 106 82 112 98 114 C 80 118 62 110 56 92 Z"),
]}

E["lips"] = {"preview": [0.92, 0.12, 0.3], "parts": [
    part("shade", "M 28 100 C 48 82 70 64 86 72 C 92 76 96 80 100 80 C 104 80 108 76 114 72 "
                  "C 130 64 152 82 172 100 C 140 98 120 96 100 100 C 80 96 60 98 28 100 Z"),
    part("base", "M 28 100 C 60 106 80 104 100 106 C 120 104 140 106 172 100 C 152 132 124 144 100 144 "
                 "C 76 144 48 132 28 100 Z"),
    part("ink", "M 30 100 C 60 99 80 97 100 102 C 120 97 140 99 170 100 C 140 104 120 103 100 107 "
                "C 80 103 60 104 30 100 Z"),
    part("light", "M 74 120 C 90 113 110 113 126 120 C 110 127 90 127 74 120 Z"),
    part("light", "M 62 84 C 70 78 80 76 86 80 C 78 82 70 86 64 90 Z"),
]}

E["bomb"] = {"preview": [0.16, 0.18, 0.26], "parts": [
    part("accent", "M 142 60 C 150 40 166 32 180 40 L 177 47 C 166 41 155 47 149 63 Z", [0.82, 0.68, 0.45]),
    part("base", circle(92, 118, 58)),
    part("shade", "M 150 118 C 150 150 124 176 92 176 C 60 176 34 150 34 118 C 50 150 80 164 110 158 "
                  "C 132 152 146 138 150 118 Z"),
    part("accent", "M 116 66 L 140 52 L 154 74 L 130 88 Z", [0.52, 0.55, 0.62]),
    part("light", "M 56 100 C 56 86 76 78 86 86 C 90 92 80 104 68 108 C 60 108 56 104 56 100 Z"),
    part("light", circle(94, 80, 4)),
]}

E["diamond"] = {"preview": [0.6, 0.88, 1.0], "parts": [
    part("base", "M 40 76 L 160 76 L 100 168 Z"),
    part("light", "M 40 76 L 84 76 L 100 168 Z"),
    part("shade", "M 116 76 L 160 76 L 100 168 Z"),
    part("shade", "M 40 76 L 66 44 L 84 76 Z"),
    part("light", "M 66 44 L 100 44 L 84 76 Z"),
    part("base", "M 84 76 L 100 44 L 116 76 Z"),
    part("light", "M 100 44 L 134 44 L 116 76 Z"),
    part("shade", "M 116 76 L 134 44 L 160 76 Z"),
    part("accent", "M 70 52 L 76 52 L 72 60 Z", WHITE),
]}

E["envelope"] = {"preview": [0.86, 0.08, 0.1], "parts": [
    part("base", "M 58 30 L 142 30 L 142 170 L 58 170 Z"),
    part("shade", "M 58 30 L 142 30 L 142 64 C 128 84 72 84 58 64 Z"),
    part("accent", circle(100, 80, 15), [1.0, 0.8, 0.26]),
    part("base", star(100, 80, 8, 0.5, 4)),
    part("accent", "M 66 148 L 134 148 L 134 154 L 66 154 Z", [1.0, 0.8, 0.26]),
    part("accent", circle(100, 120, 11), [1.0, 0.8, 0.26]),
    part("base", "M 95 115 L 105 115 L 105 125 L 95 125 Z"),
    part("light", "M 62 34 L 68 34 L 68 160 L 62 160 Z"),
]}

heart = ("M 100 64 C 90 40 50 36 40 66 C 32 96 62 124 100 160 C 138 124 168 96 160 66 "
         "C 150 36 110 40 100 64 Z")
E["heart_hands"] = {"preview": SKIN, "parts": [
    part("accent", "M 100 80 C 90 62 60 62 60 84 C 60 102 80 118 100 134 C 120 118 140 102 140 84 "
                   "C 140 62 110 62 100 80 Z", [1.0, 0.36, 0.5]),
    part("shade", "M 40 74 C 30 112 40 150 70 182 L 100 182 L 98 154 C 62 122 38 100 40 74 Z"),
    part("base", "M 100 68 C 86 40 44 36 38 72 C 34 98 58 120 98 156 L 102 142 C 72 116 52 98 54 78 "
                 "C 56 58 84 56 94 78 Z"),
    part("shade", mirror("M 40 74 C 30 112 40 150 70 182 L 100 182 L 98 154 C 62 122 38 100 40 74 Z")),
    part("base", mirror("M 100 68 C 86 40 44 36 38 72 C 34 98 58 120 98 156 L 102 142 C 72 116 52 98 54 78 "
                        "C 56 58 84 56 94 78 Z")),
    part("light", "M 48 66 C 54 52 70 48 80 54 C 68 56 58 62 54 74 Z"),
]}

E["laughing_face"] = {"preview": YELLOW, "parts": [
    part("base", circle(100, 100, 70)),
    part("shade", face_shade),
    part("ink", "M 60 78 L 78 64 L 96 78 L 91 83 L 78 73 L 65 83 Z"),
    part("ink", mirror("M 60 78 L 78 64 L 96 78 L 91 83 L 78 73 L 65 83 Z")),
    part("ink", "M 54 102 L 146 102 C 142 140 122 158 100 158 C 78 158 58 140 54 102 Z"),
    part("accent", "M 58 104 L 142 104 L 139 116 L 61 116 Z", WHITE),
    part("accent", "M 76 144 C 86 130 114 130 124 144 C 114 154 86 154 76 144 Z", [0.95, 0.35, 0.42]),
    part("accent", "M 36 70 C 20 86 16 104 26 110 C 38 114 44 98 36 70 Z", BLUE_TEAR),
    part("accent", mirror("M 36 70 C 20 86 16 104 26 110 C 38 114 44 98 36 70 Z"), BLUE_TEAR),
]}

E["crying_face"] = {"preview": YELLOW, "parts": [
    part("base", circle(100, 100, 70)),
    part("shade", face_shade),
    part("ink", "M 56 64 L 88 54 L 90 60 L 58 71 Z"),
    part("ink", mirror("M 56 64 L 88 54 L 90 60 L 58 71 Z")),
    part("ink", "M 60 84 C 68 94 84 94 92 84 L 89 80 C 82 88 70 88 63 80 Z"),
    part("ink", mirror("M 60 84 C 68 94 84 94 92 84 L 89 80 C 82 88 70 88 63 80 Z")),
    part("ink", "M 68 146 C 74 114 126 114 132 146 C 120 140 80 140 68 146 Z"),
    part("accent", "M 64 92 L 78 92 L 76 176 L 62 176 Z", BLUE_TEAR),
    part("accent", mirror("M 64 92 L 78 92 L 76 176 L 62 176 Z"), BLUE_TEAR),
]}

E["angry_face"] = {"preview": [1.0, 0.34, 0.18], "parts": [
    part("base", circle(100, 100, 70)),
    part("shade", face_shade),
    part("ink", "M 50 60 L 92 80 L 88 89 L 47 70 Z"),
    part("ink", mirror("M 50 60 L 92 80 L 88 89 L 47 70 Z")),
    part("ink", circle(74, 98, 8)),
    part("ink", circle(126, 98, 8)),
    part("ink", "M 64 148 C 80 124 120 124 136 148 L 129 152 C 116 136 84 136 71 152 Z"),
]}

left_hand = ("M 100 24 C 94 24 90 30 88 38 C 80 62 70 92 64 118 C 60 140 64 156 76 166 L 100 166 Z")
E["praying_hands"] = {"preview": SKIN, "parts": [
    part("base", left_hand),
    part("shade", mirror(left_hand)),
    part("light", "M 92 36 C 84 58 76 86 70 112 C 70 92 80 60 92 36 Z"),
    part("shade", "M 99 26 L 101 26 L 101 166 L 99 166 Z"),
    part("shade", "M 90 52 L 97 46 L 97 49 L 91 55 Z"),
    part("shade", "M 86 66 L 97 58 L 97 61 L 87 69 Z"),
    part("shade", "M 82 80 L 97 70 L 97 73 L 83 83 Z"),
    part("light", mirror("M 90 52 L 97 46 L 97 49 L 91 55 Z")),
    part("light", mirror("M 86 66 L 97 58 L 97 61 L 87 69 Z")),
    part("light", mirror("M 82 80 L 97 70 L 97 73 L 83 83 Z")),
    part("light", "M 98 100 C 86 104 80 118 84 132 C 88 140 96 140 98 134 Z"),
    part("base", mirror("M 98 100 C 86 104 80 118 84 132 C 88 140 96 140 98 134 Z")),
    part("accent", "M 68 162 L 132 162 L 136 186 L 64 186 Z", [0.84, 0.88, 1.0]),
    part("accent", "M 68 162 L 132 162 L 132 167 L 68 167 Z", [0.7, 0.75, 0.92]),
]}

E["heart_left"] = {"preview": [0.95, 0.15, 0.3], "parts": [
    part("base", "M 100 64 L 92 84 L 106 100 L 94 118 L 104 136 L 100 160 C 62 124 32 96 40 66 "
                 "C 50 36 90 40 100 64 Z"),
    part("light", "M 54 64 C 58 54 72 50 80 56 C 70 58 62 64 58 74 Z"),
]}

E["heart_right"] = {"preview": [0.95, 0.15, 0.3], "parts": [
    part("base", "M 100 64 C 110 40 150 36 160 66 C 168 96 138 124 100 160 L 104 136 L 94 118 L 106 100 "
                 "L 92 84 Z"),
    part("shade", "M 160 66 C 168 96 138 124 100 160 L 104 150 C 132 120 152 98 152 72 Z"),
]}

E["shield"] = {"preview": [0.3, 0.7, 1.0], "parts": [
    part("base", "M 100 28 L 162 48 C 162 112 140 152 100 174 C 60 152 38 112 38 48 Z"),
    part("shade", "M 100 28 L 162 48 C 162 112 140 152 100 174 Z"),
    part("light", "M 100 40 L 52 56 C 52 108 70 140 100 160 C 76 138 62 108 62 62 Z"),
    part("light", "M 68 84 L 100 106 L 132 84 L 132 102 L 100 124 L 68 102 Z"),
]}

E["rocket"] = {"preview": [0.92, 0.94, 0.98], "parts": [
    part("accent", "M 72 96 L 48 134 L 48 150 L 74 128 Z", [0.9, 0.2, 0.2]),
    part("accent", mirror("M 72 96 L 48 134 L 48 150 L 74 128 Z"), [0.72, 0.12, 0.14]),
    part("accent", "M 84 120 L 116 120 L 112 136 L 88 136 Z", [0.45, 0.47, 0.52]),
    part("base", "M 100 20 C 122 38 130 72 128 122 L 72 122 C 70 72 78 38 100 20 Z"),
    part("shade", "M 100 20 C 122 38 130 72 128 122 L 108 122 C 112 80 110 44 100 20 Z"),
    part("accent", "M 100 20 C 110 28 116 36 120 48 L 80 48 C 84 36 90 28 100 20 Z", [0.9, 0.2, 0.2]),
    part("light", circle(100, 76, 15)),
    part("accent", circle(100, 76, 11), [0.28, 0.58, 0.95]),
    part("light", circle(96, 72, 3)),
]}

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))

def swift_name(name):
    head, *rest = name.split("_")
    return head + "".join(w.capitalize() for w in rest)

def write_swift(path):
    lines = [
        "// Generated by tools/emblems/emblems.py; do not edit. Original designs (AGENTS rule 9).",
        "",
        "extension EffectEmblem {",
        "    /// The parts of each emblem, bottom to top, in the 200 × 200 design box.",
        "    static let geometry: [EffectEmblem: [Part]] = [",
    ]
    for name, e in E.items():
        lines.append(f"        .{swift_name(name)}: [")
        for p in e["parts"]:
            role = p["role"]
            if role == "accent":
                r, g, b = p["color"]
                role_s = f".accent(EffectColor(red: {r}, green: {g}, blue: {b}))"
            else:
                role_s = f".{role}"
            lines.append(f"            Part({role_s}, \"{p['d']}\"),")
        lines.append("        ],")
    lines += ["    ]", "}", ""]
    open(path, "w").write("\n".join(lines))

if __name__ == "__main__":
    json.dump({swift_name(k): v for k, v in E.items()}, open(os.path.join(HERE, "emblems.json"), "w"), indent=1)
    write_swift(os.path.join(ROOT, "packages/ios/Sources/HaloFX/Engine/EffectEmblem+Geometry.swift"))
    print(len(E), "emblems")
