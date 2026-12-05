"""H02 masterplan base: site plan of a window of the H01v2 landscape (heights, water, roads, massing blocks).

python -I -X utf8 tools/hollowmere/h02/masterplan/siteplan.py <out.png> [x0 z0 x1 z1] [plan.json]
World studs, north = -Z (up on the sheet). plan.json (optional) overlays plots/streets from masterplan.py.
"""
import json
import sys

import numpy as np
from PIL import Image, ImageDraw

L = np.load("docs/production/hollowmere/H01v2/landscape.npz", allow_pickle=True)
H, W = L["h"], L["water"]
EXT, CELL = int(L["extent"]), int(L["cell"])
ROADS = json.loads(str(L["roads"]))
BLOCKS = L["blocks"]
out = sys.argv[1]
x0, z0, x1, z1 = (float(v) for v in sys.argv[2:6]) if len(sys.argv) > 5 else (-90, -300, 180, -120)
plan = json.load(open(sys.argv[6], encoding="utf-8")) if len(sys.argv) > 6 else None
PX = 7  # pixels per stud


def to_px(x, z):
    return (x - x0) * PX, (z - z0) * PX


def hsample(x, z):
    fx, fz = (x + EXT) / CELL, (z + EXT) / CELL
    i, j = int(np.clip(np.floor(fx), 0, H.shape[1] - 2)), int(np.clip(np.floor(fz), 0, H.shape[0] - 2))
    tx, tz = fx - i, fz - j
    a = H[j, i] * (1 - tx) + H[j, i + 1] * tx
    b = H[j + 1, i] * (1 - tx) + H[j + 1, i + 1] * tx
    return a * (1 - tz) + b * tz


def wet(x, z):
    return W[int(round((z + EXT) / CELL)), int(round((x + EXT) / CELL))] > -900


w, h = int((x1 - x0) * PX), int((z1 - z0) * PX)
xs = np.linspace(x0, x1, w // 4)
zs = np.linspace(z0, z1, h // 4)
hh = np.array([[hsample(x, z) for x in xs] for z in zs])
ww = np.array([[wet(x, z) for x in xs] for z in zs])
lo, hi = np.percentile(hh, 2), np.percentile(hh, 98)
t = np.clip((hh - lo) / max(hi - lo, 1), 0, 1)
rgb = np.stack([150 + 70 * t, 170 + 50 * t, 120 + 50 * t], -1)
band = (np.floor(hh / 2) % 2 == 0)  # 2-stud contour bands
rgb = rgb * np.where(band[..., None], 1.0, 0.94)
rgb[ww] = (110, 160, 190)
img = Image.fromarray(rgb.astype(np.uint8)).resize((w, h), Image.NEAREST)
d = ImageDraw.Draw(img)
# contour labels every 4 studs along the left edge
for zz in range(int(z0) + 10, int(z1), 20):
    for xx in range(int(x0) + 6, int(x1), 40):
        d.text(to_px(xx, zz), f"{hsample(xx, zz):.0f}", fill=(90, 90, 80))
for r in ROADS:
    pts = [to_px(*p) for p in r["pts"]]
    if any(x0 - 20 < p[0] < x1 + 20 and z0 - 20 < p[1] < z1 + 20 for p in r["pts"]):
        if plan:  # superseded H01v2 route: thin trace only
            d.line(pts, fill=(150, 130, 100), width=1)
        else:
            d.line(pts, fill=(205, 190, 160), width=int(8 * PX))
            d.line(pts, fill=(120, 100, 80), width=1)
for b in BLOCKS:
    cx, cy, cz, sx, sy, sz, rot = b[:7]
    if not (x0 < cx < x1 and z0 < cz < z1):
        continue
    c, s = np.cos(rot), np.sin(rot)
    corners = [(cx + c * u * sx / 2 - s * v * sz / 2, cz + s * u * sx / 2 + c * v * sz / 2) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    d.polygon([to_px(*p) for p in corners], outline=(170, 60, 60), width=2)
if plan:
    for s in plan.get("streets", []):
        d.line([to_px(*p) for p in s["pts"]], fill=(232, 222, 198), width=int(2 * s["half"] * PX))
    for sq in plan.get("open") or [plan.get("square")]:
        if not sq:
            continue
        d.polygon([to_px(*q) for q in sq["poly"]], fill=(226, 214, 186), outline=(120, 100, 80), width=2)
        if "quay_edge" in sq:
            d.line([to_px(*q) for q in sq["quay_edge"]], fill=(110, 100, 90), width=5)
    for u in plan.get("underground", []):
        if "poly" in u:
            d.polygon([to_px(*q) for q in u["poly"]], outline=(130, 40, 160), width=3)
        else:
            d.line([to_px(*q) for q in u["line"]], fill=(130, 40, 160), width=3)
    for p in plan.get("plots", []):
        d.polygon([to_px(*q) for q in p["poly"]], outline=(40, 60, 120), width=3)
        d.polygon([to_px(*q) for q in p["building"]], fill=tuple(p.get("fill", (236, 226, 200))), outline=(60, 40, 30), width=2)
        dx, dz = p["door"]
        d.ellipse([to_px(dx - 1.2, dz - 1.2), to_px(dx + 1.2, dz + 1.2)], fill=(200, 40, 40))
        cx = sum(q[0] for q in p["building"]) / 4
        cz = sum(q[1] for q in p["building"]) / 4
        d.text((to_px(cx, cz)[0] - 20, to_px(cx, cz)[1] - 6), p["label"], fill=(20, 20, 20))
    for m in plan.get("marks", []):
        x, z = m["at"]
        d.rectangle([to_px(x - 1.5, z - 1.5), to_px(x + 1.5, z + 1.5)], fill=(30, 90, 40))
        d.text((to_px(x, z)[0] + 8, to_px(x, z)[1] - 6), m["label"], fill=(20, 60, 20))
# grid + north arrow
for gx in range(int(np.ceil(x0 / 20) * 20), int(x1), 20):
    d.line([to_px(gx, z0), to_px(gx, z0 + 3)], fill=(60, 60, 60))
    d.text((to_px(gx, z0)[0] + 2, 4), str(gx), fill=(40, 40, 40))
for gz in range(int(np.ceil(z0 / 20) * 20), int(z1), 20):
    d.line([to_px(x0, gz), to_px(x0 + 3, gz)], fill=(60, 60, 60))
    d.text((4, to_px(x0, gz)[1] + 2), str(gz), fill=(40, 40, 40))
d.text((w - 60, 10), "N ^ (-Z)", fill=(0, 0, 0))
img.save(out)
print("site plan", out, img.size)
