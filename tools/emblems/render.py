"""Preview emblem geometry (tools/emblems/emblems.json) on any machine: flattens the path parts and draws them with the
same roles the renderers use. Usage: python3 -I render.py emblems.json out.png"""
import json, re, sys
from PIL import Image, ImageDraw

def flatten(d, steps=14):
    toks = re.findall(r'[MLQCZ]|-?\d+(?:\.\d+)?', d)
    polys, cur, i, pos = [], [], 0, (0, 0)
    def num():
        nonlocal i
        v = float(toks[i]); i += 1; return v
    while i < len(toks):
        c = toks[i]; i += 1
        if c == 'M':
            if len(cur) > 2: polys.append(cur)
            pos = (num(), num()); cur = [pos]
        elif c == 'L':
            pos = (num(), num()); cur.append(pos)
        elif c == 'Q':
            cx, cy, x, y = num(), num(), num(), num(); p0 = pos
            for k in range(1, steps + 1):
                t = k / steps
                cur.append(((1-t)**2*p0[0] + 2*(1-t)*t*cx + t*t*x, (1-t)**2*p0[1] + 2*(1-t)*t*cy + t*t*y))
            pos = (x, y)
        elif c == 'C':
            a, b, cc, dd, x, y = (num() for _ in range(6)); p0 = pos
            for k in range(1, steps + 1):
                t = k / steps; u = 1 - t
                cur.append((u**3*p0[0] + 3*u*u*t*a + 3*u*t*t*cc + t**3*x, u**3*p0[1] + 3*u*u*t*b + 3*u*t*t*dd + t**3*y))
            pos = (x, y)
        elif c == 'Z':
            if len(cur) > 2: polys.append(cur)
            cur = []
    if len(cur) > 2: polys.append(cur)
    return polys

def shade(c, k): return tuple(int(max(0, min(255, v * k))) for v in c)

def draw(emblem, base, size=200, scale=4, bg=(24, 24, 32)):
    img = Image.new('RGB', (size * scale, size * scale), bg)
    g = ImageDraw.Draw(img)
    for part in emblem['parts']:
        role = part['role']
        col = {'base': base, 'shade': shade(base, 0.62), 'light': tuple(int(v + (255 - v) * 0.6) for v in base),
               'ink': (40, 26, 20)}.get(role)
        if col is None: col = tuple(int(v * 255) for v in part['color'])
        for poly in flatten(part['d']):
            g.polygon([(x * scale * size / 200, y * scale * size / 200) for x, y in poly], fill=col)
    return img.resize((size, size), Image.LANCZOS)

if __name__ == '__main__':
    data = json.load(open(sys.argv[1]))
    names = list(data)
    cols = 5
    sheet = Image.new('RGB', (cols * 210, ((len(names) + cols - 1) // cols) * 230), (12, 12, 16))
    g = ImageDraw.Draw(sheet)
    for k, name in enumerate(names):
        e = data[name]
        base = tuple(int(v * 255) for v in e['preview'])
        x, y = (k % cols) * 210 + 5, (k // cols) * 230 + 5
        sheet.paste(draw(e, base), (x, y))
        g.text((x + 4, y + 204), name, fill=(230, 230, 230))
    sheet.save(sys.argv[2])
