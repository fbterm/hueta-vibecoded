import os, math, glob
import numpy as np
from PIL import Image, ImageFilter, ImageEnhance, ImageDraw

OUT = "/tmp/opencode/modern"
PBR = OUT + "/pbr"
ICON = OUT + "/icons"
os.makedirs(PBR, exist_ok=True); os.makedirs(ICON, exist_ok=True)

def noise(w, h, scale, seed):
    rng = np.random.default_rng(seed)
    sw = max(2, int(w / scale)); sh = max(2, int(h / scale))
    small = (rng.random((sh, sw)) * 255).astype(np.uint8)
    im = Image.fromarray(small, 'L').resize((w, h), Image.Resampling.BICUBIC)
    return np.asarray(im, dtype=np.float32) / 255.0

def fbm(w, h, seed, octaves=(256, 96, 32, 8, 2)):
    acc = np.zeros((h, w), np.float32)
    amp = 1.0; tot = 0.0
    for i, s in enumerate(octaves):
        acc += noise(w, h, s, seed + i * 97) * amp
        tot += amp; amp *= 0.55
    return acc / tot

def height_to_normal(h, strength=3.0):
    gy, gx = np.gradient(h.astype(np.float32))
    nx = -gx * strength; ny = -gy * strength; nz = np.ones_like(h)
    inv = 1.0 / np.sqrt(nx*nx + ny*ny + nz*nz)
    rgb = np.stack([(nx*inv*0.5+0.5), (ny*inv*0.5+0.5), (nz*inv*0.5+0.5)], axis=-1)
    return Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8), 'RGB')

def save_pbr(name, albedo, height, rough):
    Image.fromarray((np.clip(albedo, 0, 1) * 255).astype(np.uint8), 'RGB').save(f"{PBR}/{name}_albedo.png")
    height_to_normal(height, 4.0).save(f"{PBR}/{name}_normal.png")
    Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8), 'L').save(f"{PBR}/{name}_rough.png")

# ---- Sandstone blocks (2048) ----
W = H = 2048
rng = np.random.default_rng(101)
rows, cols = 8, 4
hh, ww = H // rows, W // cols
base = fbm(W, H, 11)
grain = fbm(W, H, 220, (16, 6, 2, 1))
Y, X = np.mgrid[0:H, 0:W]
br = (Y // hh).astype(np.int32)
shift = (br % 2) * (ww // 2)
bc = ((X + shift) // ww).astype(np.int32)
block_rand = rng.random((rows + 1, cols + 2)).astype(np.float32)
bvar = block_rand[br, bc]
mortar_y = (Y % hh) < 7
mortar_x = ((X + shift) % ww) < 7
mortar = mortar_y | mortar_x
# beveled edge near mortar
edge_y = np.minimum(Y % hh, hh - (Y % hh))
edge_x = np.minimum((X + shift) % ww, ww - ((X + shift) % ww))
edge = np.minimum(edge_y, edge_x)
bevel = np.clip((edge - 7) / 14.0, 0, 1)
height = 0.55 + (base - 0.5) * 0.16 + (grain - 0.5) * 0.08 + bevel * 0.35
height[mortar] = 0.12 + (grain[mortar] - 0.5) * 0.04
tint = 0.86 + bvar * 0.22 + (base - 0.5) * 0.22 + (grain - 0.5) * 0.10
albedo = np.stack([tint * 0.86, tint * 0.775, tint * 0.63], axis=-1)
albedo[mortar] *= 0.55
albedo *= (0.75 + 0.25 * bevel)[..., None]
rough = np.clip(0.68 + (base - 0.5) * 0.25 - bevel * 0.10, 0.35, 0.95)
rough[mortar] = 0.92
save_pbr("sandstone", albedo, height, rough)

# ---- Floor tiles (2048) ----
W = H = 2048
base = fbm(W, H, 301)
fine = fbm(W, H, 902, (24, 8, 2, 1))
Y, X = np.mgrid[0:H, 0:W]
tile = 256
grout = ((X % tile) < 4) | ((Y % tile) < 4)
tx, ty = X // tile, Y // tile
trng = rng.random((H // tile + 1, W // tile + 1)).astype(np.float32)
tvar = trng[ty, tx]
edge = np.minimum(np.minimum(X % tile, tile - (X % tile)), np.minimum(Y % tile, tile - (Y % tile)))
bev = np.clip((edge - 4) / 10.0, 0, 1)
height = 0.6 + (base - 0.5) * 0.10 + (fine - 0.5) * 0.05 + bev * 0.25
height[grout] = 0.15
tint = 0.88 + tvar * 0.13 + (base - 0.5) * 0.16 + (fine - 0.5) * 0.08
albedo = np.stack([tint * 0.91, tint * 0.87, tint * 0.79], axis=-1)
albedo[grout] *= 0.58
rough = np.clip(0.42 + (base - 0.5) * 0.22 + (1 - bev) * 0.12, 0.25, 0.85)
rough[grout] = 0.92
save_pbr("floor", albedo, height, rough)

# ---- Wood crate (1024) ----
W = H = 1024
base = fbm(W, H, 505)
grain = noise(W, H, 3, 77)
Y, X = np.mgrid[0:H, 0:W]
planks = 6; ph = H // planks
p_y = Y % ph
seam = p_y < 6
# horizontal wood grain streaks
grainv = np.sin((X * 0.045 + base * 11.0 + (Y // ph) * 3.1)) * 0.5 + 0.5
frame = (X < 78) | (X > W - 78) | (Y < 78) | (Y > H - 78)
diag = ((np.abs(X - Y) < 46) | (np.abs(X + Y - W) < 46)) & (~frame)
height = 0.52 + grainv * 0.10 + (base - 0.5) * 0.10
height[seam] = 0.10
height[frame] = 0.78 + (base[frame] - 0.5) * 0.08
height[diag] = 0.72
tint = 0.52 + grainv * 0.18 + (base - 0.5) * 0.20
albedo = np.stack([tint * 1.00, tint * 0.66, tint * 0.38], axis=-1)
albedo[seam] *= 0.42
albedo[diag] *= 0.82
rough = np.clip(0.70 + (base - 0.5) * 0.20, 0.45, 0.92)
save_pbr("crate", albedo, height, rough)

# ---- Brushed metal (1024) ----
W = H = 1024
base = fbm(W, H, 808, (128, 32, 8, 2))
streak = noise(W, H, 2, 809)
Y, X = np.mgrid[0:H, 0:W]
h = 0.5 + (streak - 0.5) * 0.06 + (base - 0.5) * 0.08
v = 0.55 + (streak - 0.5) * 0.10 + (base - 0.5) * 0.08
albedo = np.stack([v * 0.88, v * 0.91, v * 0.96], axis=-1)
rough = np.clip(0.32 + (streak - 0.5) * 0.18 + (base - 0.5) * 0.12, 0.16, 0.62)
save_pbr("metal", albedo, h, rough)

# ---- Fabric detail (512) ----
W = H = 512
Y, X = np.mgrid[0:H, 0:W]
weave = (np.sin(X * 1.1) * np.sin(Y * 1.1)) * 0.5 + 0.5
base = fbm(W, H, 909, (64, 16, 4))
h = 0.5 + weave * 0.12 + (base - 0.5) * 0.06
v = 0.78 + weave * 0.10 + (base - 0.5) * 0.10
albedo = np.stack([v, v, v], axis=-1)
rough = np.clip(0.80 + (base - 0.5) * 0.12, 0.6, 0.95)
save_pbr("fabric", albedo, h, rough)

# ---- High-res antialiased HUD icons (4x supersampled from Godot originals) ----
for src in sorted(glob.glob("/tmp/opencode/cs_assets/icons/*.png")):
    name = os.path.splitext(os.path.basename(src))[0]
    im = Image.open(src).convert('RGBA')
    scale = 4
    big = im.resize((im.width * scale, im.height * scale), Image.Resampling.LANCZOS)
    big = big.filter(ImageFilter.UnsharpMask(radius=1.2, percent=90, threshold=3))
    big.save(f"{ICON}/{name}.png")

# ---- Beveled cube OBJ (100cm, 3cm bevel, smooth normals, UVs) ----
def gen_bevel_cube(path, half=50.0, bevel=3.0, seg=3):
    # Build subdivided rounded cube via cube sphere projection with superellipsoid exponent
    verts = []; uvs = []; faces = []
    n = seg * 2 + 1
    # Generate each of 6 faces with grid, then project to rounded box
    faces_def = [
        ((0,0,1), (1,0,0), (0,1,0)), ((0,0,-1), (-1,0,0), (0,1,0)),
        ((1,0,0), (0,0,-1), (0,1,0)), ((-1,0,0), (0,0,1), (0,1,0)),
        ((0,1,0), (1,0,0), (0,0,-1)), ((0,-1,0), (1,0,0), (0,0,1)),
    ]
    def rnd(v): return tuple(round(c, 4) for c in v)
    vmap = {}
    def add_vertex(p):
        # rounded box: inner box half-bevel + sphere offset of radius bevel
        inner = half - bevel
        q = [max(-inner, min(inner, c)) for c in p]
        d = [p[i] - q[i] for i in range(3)]
        ln = math.sqrt(sum(c*c for c in d))
        if ln > 1e-6:
            out = [q[i] + d[i] / ln * bevel for i in range(3)]
        else:
            out = list(p)
        key = rnd(out)
        if key not in vmap:
            vmap[key] = len(verts) + 1
            verts.append(key)
        return vmap[key]
    for normal, uaxis, vaxis in faces_def:
        grid = []
        for j in range(n + 1):
            row = []
            tv = (j / n) * 2 - 1
            for i in range(n + 1):
                tu = (i / n) * 2 - 1
                p = tuple(normal[k] * half + uaxis[k] * tu * half + vaxis[k] * tv * half for k in range(3))
                row.append(add_vertex(p))
            grid.append(row)
        for j in range(n):
            for i in range(n):
                a, b, c, d = grid[j][i], grid[j][i+1], grid[j+1][i+1], grid[j+1][i]
                if (a, b, c, d) != (a, a, a, a):
                    faces.append((a, b, c, d))
    # Simple box UV per face normal (approximate planar projection)
    uvs = []
    for a, b, c, d in faces:
        pts = [verts[a-1], verts[b-1], verts[c-1], verts[d-1]]
        # choose dominant varying axes
        ax = max(range(3), key=lambda k: max(p[k] for p in pts) - min(p[k] for p in pts))
        ay = max([k for k in range(3) if k != ax], key=lambda k: max(p[k] for p in pts) - min(p[k] for p in pts))
        for p in pts:
            uvs.append(((p[ax] / half + 1) * 0.5, (p[ay] / half + 1) * 0.5))
    with open(path, 'w') as f:
        f.write("# Modern beveled cube 100cm, generated for CS Mini\n")
        for v in verts: f.write(f"v {v[0]} {v[1]} {v[2]}\n")
        for i, uv in enumerate(uvs): f.write(f"vt {uv[0]:.4f} {uv[1]:.4f}\n")
        for fi, (a,b,c,d) in enumerate(faces):
            o = fi * 4 + 1
            f.write(f"f {a}/{o} {b}/{o+1} {c}/{o+2} {d}/{o+3}\n")
    print("bevel cube:", len(verts), "verts", len(faces), "faces")

gen_bevel_cube(OUT + "/SM_BevelCube.obj", 50.0, 3.5, 4)
print("DONE")
