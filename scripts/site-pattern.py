"""Generate site/hero-pattern.svg: a triangle lattice that thickens toward one corner. Usage: python3 scripts/site-pattern.py site/hero-pattern.svg"""
import math, random, sys

random.seed(7)
W, H, S = 720, 440, 18            # canvas, triangle side
h = S * math.sqrt(3) / 2
STOPS = [(0.0, (59, 91, 219)), (0.55, (150, 178, 255)), (1.0, (233, 196, 106))]  # the logo: blue, pale blue, gold
FOCUS = (W * 0.86, H * 0.18)      # brightest point
REACH = 560

def colour(t):
    t = max(0.0, min(1.0, t))
    for (a, ca), (b, cb) in zip(STOPS, STOPS[1:]):
        if t <= b:
            k = (t - a) / (b - a)
            return "#%02x%02x%02x" % tuple(round(x + (y - x) * k) for x, y in zip(ca, cb))
    return "#%02x%02x%02x" % STOPS[-1][1]

out = []
rows = int(H / h) + 2
cols = int(W / (S / 2)) + 2
for r in range(rows):
    for c in range(cols):
        x0 = c * S / 2 - S / 2
        y0 = r * h
        up = (r + c) % 2 == 0
        pts = [(x0, y0 + h), (x0 + S / 2, y0), (x0 + S, y0 + h)] if up else \
              [(x0, y0), (x0 + S, y0), (x0 + S / 2, y0 + h)]
        cx, cy = sum(p[0] for p in pts) / 3, sum(p[1] for p in pts) / 3
        d = math.hypot(cx - FOCUS[0], (cy - FOCUS[1]) * 1.25) / REACH
        fall = max(0.0, 1 - d) ** 1.8
        if fall < 0.03 or random.random() > 0.35 + 0.65 * fall:
            continue
        op = fall * random.uniform(0.25, 1.0)
        if op < 0.03:
            continue
        t = (cx / W) * 0.55 + (1 - cy / H) * 0.45 + random.uniform(-0.08, 0.08)
        p = " ".join("%g,%g" % (round(x, 1), round(y, 1)) for x, y in pts)
        out.append('<polygon points="%s" fill="%s" fill-opacity="%.2f"/>' % (p, colour(t), op))

svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" preserveAspectRatio="xMaxYMin slice">'
       '<g stroke="none">%s</g></svg>\n') % (W, H, "".join(out))
open(sys.argv[1], "w").write(svg)
print(len(out), "triangles,", len(svg), "bytes")
