"""H02 village-core texture sets (adds to tools/hollowmere/h02/textures.py, which stays untouched for the cottage):
Tile (plain clay roof tiles), Thatch (long-straw), Brick, Ashlar (dressed limestone), Flag (worn floor flags).
python -I -X utf8 village_textures.py <out_dir>   (numpy + Pillow; seeded, deterministic)
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "..", "textures.py"), encoding="utf-8").read()
ns = {"__name__": "texlib", "sys": sys, "__file__": os.path.join(HERE, "..", "textures.py")}
sys_argv = sys.argv
exec(compile(src[: src.index("N = 1024")], "textures.py", "exec"), ns)  # helpers only: noise, fbm, ridged, mix, write
OUT = sys_argv[1] if len(sys_argv) > 1 else "textures"
os.makedirs(OUT, exist_ok=True)
ns["OUT"] = OUT
noise, fbm, ridged, norm01, mix, write = ns["noise"], ns["fbm"], ns["ridged"], ns["norm01"], ns["mix"], ns["write"]
N = 1024

# ---- plain clay tile: warm red-brown, sanded face, firing variation (each tile samples a random offset, so the
# broad drift gives tile-to-tile tone), dark heads, lichen and moss specks
drift = fbm(N, 2.2, 301, 2)
fine = fbm(N, 40, 302, 3)
sand = (noise(N, 300, 303) > 0.7).astype(float)
col = mix((118, 62, 46), (164, 94, 66), 0.5 * drift + 0.3 * fine + 0.2 * fbm(N, 6, 304, 2))
col = col * (0.82 + 0.3 * norm01(fbm(N, 3, 305, 2)))[..., None]
burnt = np.clip((fbm(N, 4, 306, 2) - 0.66) * 4, 0, 1)
col = mix(col, np.array((84, 50, 40), float), 0.5 * burnt)
lich = (noise(N, 26, 307) > 0.84) & (noise(N, 180, 308) > 0.5)
col = np.where(lich[..., None], mix(col, np.array((150, 150, 104), float), 0.65), col)
col = col * (1 - 0.06 * sand[..., None])
write("Tile", col, 0.6 * fine + 0.2 * drift - 0.2 * sand, 0.78 + 0.1 * fine, 5.0)

# ---- long-straw thatch (straw runs along v = up-slope): golden at the cut ends, weathered grey-brown, dark
# gaps between bundles, a few moss patches
yy, xx = np.mgrid[0:N, 0:N]
strand = noise(N, 160, 311, aniso=(1.0, 0.02))
strand2 = noise(N, 90, 312, aniso=(1.0, 0.03))
clump = fbm(N, 6, 313, 3, aniso=(1.0, 0.25))
gap = np.clip((noise(N, 22, 314, aniso=(1.0, 0.08)) - 0.72) * 5, 0, 1)
base = 0.45 * strand + 0.3 * strand2 + 0.25 * clump
col = mix((96, 74, 50), (194, 158, 104), base)
grey = fbm(N, 2, 315, 2)
col = mix(col, col.mean(-1, keepdims=True) * np.array((0.96, 0.95, 0.9)), 0.35 * grey)
col = col * (1 - 0.5 * gap[..., None])
moss = np.clip((fbm(N, 4, 316, 3) - 0.68) * 4, 0, 1) * (noise(N, 60, 317) > 0.45)
col = mix(col, np.array((74, 90, 48), float), 0.6 * moss)
write("Thatch", col, base - 0.8 * gap, 0.9 + 0.05 * strand, 10.0)

# ---- brick wall (drawn bricks: the tile is 5 x 5 studs = 4 bricks x 12 courses, 1.25 x 0.417 studs, stretcher bond):
# soft-red handmade bricks each with its own tone and a slightly rounded arris, recessed lime mortar, soot drift
yy, xx = np.mgrid[0:N, 0:N]
ch = N / 12.0
cw = N / 4.0
row = (yy // ch).astype(int)
xs = (xx + (row % 2) * cw / 2) % N
col_i = (xs // cw).astype(int)
cell = row * 7 + col_i
rnd = np.random.default_rng(321)
tone = rnd.uniform(0, 1, 12 * 7 + 7)[cell]
tone2 = rnd.uniform(0, 1, 12 * 7 + 7)[(cell * 5 + 3) % 91]
fy = (yy % ch) / ch
fx = (xs % cw) / cw
edge = np.minimum(np.minimum(fy, 1 - fy) * ch, np.minimum(fx, 1 - fx) * cw)   # px to the brick edge
mortar = edge < 5.0
round_ = np.clip(edge / 12.0, 0, 1)
f1 = fbm(N, 50, 322, 3)
col = mix((118, 56, 40), (168, 90, 60), 0.55 * tone + 0.25 * f1 + 0.2 * fbm(N, 8, 323, 2))
col = mix(col, np.array((86, 46, 36), float), 0.35 * (tone2 > 0.85))
col = mix(col, np.array((178, 124, 84), float), 0.25 * (tone2 < 0.1))
col = np.where(mortar[..., None], mix((150, 142, 128), (176, 168, 152), f1), col)
soot = np.clip((fbm(N, 3, 326, 2) - 0.62) * 3, 0, 1)
col = mix(col, np.array((60, 44, 40), float), 0.35 * soot)
h = np.where(mortar, 0.0, 0.55 + 0.45 * round_) + 0.15 * f1
write("Brick", col, h, np.where(mortar, 0.95, 0.8 + 0.08 * f1), 7.0)

# ---- ashlar: dressed warm limestone, fine tooling (diagonal drags), soft weathering
dd = fbm(N, 2, 331, 2)
ff = fbm(N, 36, 332, 3)
tool = noise(N, 70, 333, aniso=(0.25, 1.0))
col = mix((142, 124, 96), (184, 164, 130), 0.5 * dd + 0.3 * ff + 0.2 * tool)   # honey limestone
stain = np.clip((fbm(N, 3, 334, 3) - 0.6) * 3, 0, 1)
col = mix(col, np.array((112, 100, 82), float), 0.35 * stain)
lich = (noise(N, 20, 335) > 0.86) & (noise(N, 150, 336) > 0.55)
col = np.where(lich[..., None], mix(col, np.array((186, 176, 112), float), 0.5), col)
write("Ashlar", col, 0.4 * ff + 0.3 * tool + 0.3 * dd, 0.8 + 0.08 * ff, 5.0)

# ---- floor flags: worn grey sandstone, polished paths, grit in the hollows
d2 = fbm(N, 2.5, 341, 2)
f2 = fbm(N, 30, 342, 3)
col = mix((112, 106, 96), (156, 148, 132), 0.55 * d2 + 0.3 * f2 + 0.15 * fbm(N, 8, 343, 2))
wear = fbm(N, 1.5, 344, 2)
col = col * (0.88 + 0.18 * norm01(wear))[..., None]
write("Flag", col, 0.5 * f2 + 0.2 * d2, 0.7 + 0.2 * f2 - 0.15 * wear, 4.0)
print("wrote village textures", sorted(f for f in os.listdir(OUT) if f.startswith(("T_Tile", "T_Thatch", "T_Brick", "T_Ashlar", "T_Flag"))))
