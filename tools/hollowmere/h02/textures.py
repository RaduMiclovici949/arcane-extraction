"""H02 cottage texture sets: stylized, tileable, hand-painted-looking PBR maps (numpy + Pillow).

python -X utf8 tools/hollowmere/h02/textures.py <out_dir>
Writes T_<Set>_C.png (sRGB colour), T_<Set>_N.png (OpenGL normal, Roblox convention), T_<Set>_R.png (roughness),
T_Iron_M.png (metalness) and T_Props_C.png (palette atlas). Every map tiles: all noise is band-limited in the
frequency domain of a periodic grid. Colours follow MAT-09 (Hollowmere assembly): lime plaster, oak, fieldstone,
blue slate, forged iron, woven wool. No baked lighting, no text.
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
OUT = sys.argv[1] if len(sys.argv) > 1 else "textures"
os.makedirs(OUT, exist_ok=True)


def noise(n, freq, seed, aniso=(1.0, 1.0)):
    """periodic band-limited noise in [0, 1]; freq = features per tile (u, v scaled by aniso)"""
    r = np.random.default_rng(seed)
    w = r.standard_normal((n, n))
    k = np.fft.fftfreq(n) * n
    ky, kx = np.meshgrid(k, k, indexing="ij")
    rad = np.sqrt((kx / aniso[0]) ** 2 + (ky / aniso[1]) ** 2)
    f = np.exp(-(rad / max(freq, 1e-3)) ** 2)
    out = np.real(np.fft.ifft2(np.fft.fft2(w) * f))
    out -= out.min()
    return out / max(out.max(), 1e-9)


def fbm(n, freq, seed, octaves=4, aniso=(1.0, 1.0), gain=0.5):
    acc, amp, tot = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        acc += amp * noise(n, freq * 2 ** o, seed + o * 101, aniso)
        tot += amp
        amp *= gain
    return acc / tot


def ridged(n, freq, seed, octaves=3):
    acc, amp, tot = np.zeros((n, n)), 1.0, 0.0
    for o in range(octaves):
        acc += amp * (1 - np.abs(noise(n, freq * 2 ** o, seed + o * 37) * 2 - 1))
        tot += amp
        amp *= 0.5
    return acc / tot


def norm01(a):
    a = a - a.min()
    return a / max(a.max(), 1e-9)


def mix(c0, c1, t):
    t = np.clip(t, 0, 1)[..., None]
    return np.array(c0, float) * (1 - t) + np.array(c1, float) * t


def normal(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx, ny = -dx * strength, dy * strength          # OpenGL: green = +v (image rows run downward)
    nz = np.ones_like(h)
    l = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / l, ny / l, nz / l], -1) * 0.5 + 0.5


def save(name, arr, mode="RGB"):
    a = np.clip(arr, 0, 1 if arr.max() <= 1.0001 else 255)
    if a.max() <= 1.0001:
        a = a * 255
    img = Image.fromarray(a.astype(np.uint8), mode if a.ndim == 3 else "L")
    img.save(os.path.join(OUT, name), optimize=True)


def write(set_name, col, h, rough, strength, metal=None):
    save(f"T_{set_name}_C.png", col)
    save(f"T_{set_name}_N.png", normal(h, strength))
    save(f"T_{set_name}_R.png", np.clip(rough, 0, 1))
    if metal is not None:
        save(f"T_{set_name}_M.png", np.clip(metal, 0, 1))


def wood(n, seed, dark, light, grain_freq=46, checks=True, knots=0):
    """grain runs along u (image x): box UVs put local x (the member's length) on u"""
    warp = fbm(n, 3, seed + 1, 3)
    g = noise(n, grain_freq, seed + 2, aniso=(0.05, 1.0))
    rings = 0.5 + 0.5 * np.sin((np.arange(n)[:, None] / n * 22 + warp * 2.4) * 2 * np.pi)
    streak = fbm(n, 2, seed + 3, 3, aniso=(0.25, 1.0))
    t = 0.45 * g + 0.25 * rings + 0.3 * streak
    h = 0.6 * g + 0.25 * rings
    if knots:
        r = np.random.default_rng(seed + 9)
        yy, xx = np.mgrid[0:n, 0:n]
        for _ in range(knots):
            cx, cy, rad = r.uniform(0, n), r.uniform(0, n), r.uniform(n * 0.008, n * 0.016)
            dx = (xx - cx + n / 2) % n - n / 2
            dy = (yy - cy + n / 2) % n - n / 2
            d = np.sqrt((dx / 2.2) ** 2 + dy ** 2) / rad
            t = np.where(d < 1, t * 0.35 + 0.0, t - 0.25 * np.exp(-(d - 1) ** 2 * 1.5) * (d < 3))
            h = np.where(d < 1, h - 0.3, h)
    if checks:
        c = noise(n, 18, seed + 4, aniso=(0.06, 1.0))
        mask = np.abs(c - 0.5) < 0.006
        gate = noise(n, 5, seed + 5) > 0.62
        crack = (mask & gate).astype(float)
        crack = np.maximum(crack, np.roll(crack, 1, axis=0) * 0.6)
        t = t - 0.55 * crack
        h = h - 0.8 * crack
    col = mix(dark, light, norm01(t))
    return col, h, t


N = 1024

# ---- lime plaster (v006: aged limewash, not new white): warm cream-ochre with broad tonal drift between
# panels (each panel samples a random offset), soft trowel mottling, thin-wash patches where the earth daub
# shows warm through, rain streaks running down (v = up on walls), hairline cracks and faint speckle
m = fbm(N, 4, 11, 4)
st = noise(N, 9, 12, aniso=(1.0, 0.35))
sp = (noise(N, 260, 13) > 0.83).astype(float)
broad = fbm(N, 1.5, 15, 2)
col = mix((178, 165, 138), (212, 200, 172), 0.15 + 0.5 * m + 0.15 * st + 0.3 * broad)
thin = np.clip((fbm(N, 5, 16, 3) - 0.6) * 4, 0, 1) * (0.6 + 0.4 * noise(N, 40, 17))
col = mix(col, np.array((176, 156, 124), float) * (0.94 + 0.12 * m[..., None]), 0.4 * thin)
streak = np.clip((noise(N, 10, 18, aniso=(1.0, 0.12)) - 0.6) * 4, 0, 1) * fbm(N, 3, 19, 2)
col = col * (1 - 0.14 * streak[..., None]) + mix((-6, -4, 0), (0, 0, 0), streak) * 0
crack = (np.abs(ridged(N, 4, 20, 2) - 0.97) < 0.008) & (noise(N, 3, 21) > 0.72)
col = col * (1 - 0.07 * crack[..., None])
col = col * (1 - 0.07 * sp[..., None])
col += (mix((-4, 0, 6), (6, 2, -6), fbm(N, 2, 14, 2)))
write("Plaster", col, 0.6 * m + 0.4 * st - 0.2 * sp - 0.5 * crack - 0.2 * thin, 0.88 + 0.08 * m, 6.0)

# ---- oak frame timber: weathered, darker, hewn checks
col, h, t = wood(N, 21, (60, 47, 36), (118, 95, 72), grain_freq=40, checks=True)  # v006: weathered, silvering, not orange
silver = fbm(N, 2, 26, 2)
col = mix(col, col.mean(-1, keepdims=True) * np.array((1.0, 1.0, 1.02)), 0.22 * silver)
adze = noise(N, 7, 25, aniso=(1.0, 0.6))
col = col * (0.92 + 0.12 * adze[..., None])
write("Oak", col, h + 0.4 * adze, 0.72 + 0.14 * (1 - norm01(t)), 9.0)

# ---- boards (floor, sarking, furniture): lighter, smoother, a few knots
col, h, t = wood(N, 31, (98, 76, 56), (152, 124, 94), grain_freq=60, checks=False, knots=7)  # v006: less orange
write("Boards", col, h, 0.62 + 0.14 * (1 - norm01(t)), 6.0)

# ---- fieldstone: warm grey, cavities, lichen
big = fbm(N, 3, 41, 3)
fine = fbm(N, 28, 42, 3)
cav = ridged(N, 6, 43, 3)
col = mix((118, 110, 98), (176, 166, 148), 0.55 * big + 0.3 * fine + 0.15 * cav)
lich_a = noise(N, 14, 44) > 0.74
lich_b = noise(N, 22, 45) > 0.78
dots = noise(N, 120, 46) > 0.55
col = np.where((lich_a & dots)[..., None], mix((176, 160, 86), (200, 182, 104), fine), col)
col = np.where((lich_b & dots)[..., None], mix((140, 150, 116), (166, 172, 136), fine), col)
col = col * (0.82 + 0.18 * norm01(cav)[..., None])
write("Stone", col, 0.55 * cav + 0.35 * fine + 0.1 * big, 0.86 + 0.08 * fine, 8.0)

# ---- slate (v006): quarry-mixed blue-grey, not saturated blue. Each slate samples a random offset, so the
# strong low-frequency drift gives every slate its own tone (blue-grey, purple-grey, green-grey, dark);
# cleavage streaks; sparse yellow-grey lichen rosettes and a few rust-iron weathering spots
drift_a = fbm(N, 2.5, 51, 2)
drift_b = fbm(N, 3.5, 52, 2)
tone = fbm(N, 3.0, 56, 2)
cleave = noise(N, 30, 53, aniso=(0.12, 1.0))
col = mix((54, 60, 72), (90, 96, 108), 0.45 * cleave + 0.35 * fbm(N, 12, 54, 3) + 0.2 * tone)
col = col + mix((-8, -4, 12), (10, 0, -6), drift_a) + mix((-4, 8, 2), (8, -2, -4), drift_b)
col = col * (0.8 + 0.32 * norm01(tone))[..., None]
spk = (noise(N, 300, 55) > 0.86).astype(float)
col = col + 12 * spk[..., None]
lich = (noise(N, 30, 57) > 0.88) & (noise(N, 220, 58) > 0.55)
col = np.where(lich[..., None], mix(col, mix((128, 130, 100), (150, 148, 112), fbm(N, 60, 59, 2)), 0.7), col)
col = mix(col, col.mean(-1, keepdims=True), 0.18)
rust = (noise(N, 10, 60) > 0.86) & (noise(N, 90, 61) > 0.6)
col = np.where(rust[..., None], mix(col, np.array((118, 82, 56), float), 0.5), col)
write("Slate", col, 0.7 * cleave + 0.3 * drift_a + 0.2 * lich, np.where(lich, 0.9, 0.5 + 0.2 * cleave), 6.0)

# ---- sooted firebox stone (v006): the inglenook's inside, blackened toward the top, warm ash at the foot
s_big = fbm(N, 3, 141, 3)
s_fine = fbm(N, 28, 142, 3)
s_cav = ridged(N, 6, 143, 3)
col = mix((62, 56, 50), (104, 96, 86), 0.55 * s_big + 0.3 * s_fine + 0.15 * s_cav)
soot = np.clip(fbm(N, 3, 144, 3) * 1.4 - 0.2, 0, 1)
col = mix(col, np.array((26, 24, 23), float), 0.75 * soot)
col = col * (0.82 + 0.18 * norm01(s_cav)[..., None])
write("Soot", col, 0.55 * s_cav + 0.35 * s_fine, 0.92 + 0.05 * s_fine, 8.0)

# ---- lead flashing (512, v006): soft grey, dressed smooth, white oxidation bloom
n3 = 512
lm = fbm(n3, 4, 151, 3)
col = mix((92, 96, 102), (128, 132, 138), 0.7 * lm + 0.3 * fbm(n3, 20, 152, 2))
ox = np.clip((fbm(n3, 6, 153, 3) - 0.62) * 5, 0, 1)
col = mix(col, np.array((170, 174, 176), float), 0.45 * ox)
write("Lead", col, 0.5 * lm, 0.55 + 0.25 * ox, 2.0)

# ---- forged iron (512): hammered, a little rust
n2 = 512
ham = ridged(n2, 14, 61, 2)
rust = (noise(n2, 9, 62) > 0.8) & (noise(n2, 60, 63) > 0.55)
col = mix((38, 36, 38), (70, 66, 66), 0.6 * ham + 0.4 * fbm(n2, 30, 64, 2))
col = np.where(rust[..., None], mix((96, 52, 34), (132, 74, 44), fbm(n2, 40, 65, 2)), col)
write("Iron", col, ham, np.where(rust, 0.85, 0.48 + 0.12 * ham), 7.0, metal=np.where(rust, 0.15, 0.75))

# ---- wool weave (512): blue ground, cream and red tartan stripes
yy, xx = np.mgrid[0:n2, 0:n2]
weave = 0.5 + 0.25 * np.sin(xx * 2 * np.pi / 6) * np.sin(yy * 2 * np.pi / 6) + 0.25 * np.sign(np.sin(xx * np.pi / 6) * np.sin(yy * np.pi / 6))
stripe = lambda a, p, w, o: ((a + o) % p) < w
cream = stripe(xx, 128, 6, 40) | stripe(yy, 128, 6, 40)
red = stripe(xx, 128, 3, 52) | stripe(yy, 128, 3, 52)
col = mix((44, 60, 110), (66, 88, 146), 0.55 * weave + 0.45 * fbm(n2, 8, 71, 2))
col = np.where(cream[..., None], mix((200, 186, 150), (226, 212, 180), weave), col)
col = np.where(red[..., None], mix((120, 40, 34), (156, 56, 46), weave), col)
write("Fabric", col, weave, 0.92 + 0.05 * weave, 3.0)

# ---- props palette atlas (8 x 8 cells, 32 px), hand-painted variation inside each cell
import ast  # noqa: E402  (cottage_lib needs bpy, so read its palette literally)

_src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "cottage_lib.py"), encoding="utf-8").read()
_tree = ast.parse(_src)
_vals = {t.targets[0].id: ast.literal_eval(t.value) for t in _tree.body
         if isinstance(t, ast.Assign) and isinstance(t.targets[0], ast.Name) and t.targets[0].id in ("PALETTE", "PAL_N")}
PALETTE, PAL_N = _vals["PALETTE"], _vals["PAL_N"]
cell = 32
pal = np.zeros((PAL_N * cell, PAL_N * cell, 3))
var = fbm(PAL_N * cell, 6, 81, 3)
for i in range(PAL_N * PAL_N):
    c = PALETTE[i] if i < len(PALETTE) else (128, 128, 128)
    r, q = divmod(i, PAL_N)
    blk = np.array(c, float) * (0.93 + 0.12 * var[r * cell:(r + 1) * cell, q * cell:(q + 1) * cell, None])
    pal[r * cell:(r + 1) * cell, q * cell:(q + 1) * cell] = blk
save("T_Props_C.png", pal)
print("wrote", sorted(os.listdir(OUT)))
