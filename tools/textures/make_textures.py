"""
Gera as texturas do mundo (todas repetem sem emenda) em assets/textures/.
Rodar: python tools/textures/make_textures.py   (precisa de numpy e pillow)
Cada material tem *_albedo.png (cor) e *_normal.png (relevo).
"""
import math
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "textures"))
N = 1024


# ---------------- ruídos que repetem nas bordas ----------------

def value_layer(size, cells, rng):
    grid = rng.random((cells, cells)).astype(np.float32)
    xs = np.linspace(0, cells, size, endpoint=False)
    x0 = np.floor(xs).astype(int)
    f = xs - x0
    f = f * f * (3 - 2 * f)
    x1 = (x0 + 1) % cells
    a = grid[np.ix_(x0, x0)]
    b = grid[np.ix_(x1, x0)]
    c = grid[np.ix_(x0, x1)]
    d = grid[np.ix_(x1, x1)]
    fy, fx = f[:, None], f[None, :]
    return a * (1 - fy) * (1 - fx) + b * fy * (1 - fx) + c * (1 - fy) * fx + d * fy * fx


def fbm(size, base=4, octaves=6, seed=0, gain=0.5):
    rng = np.random.default_rng(seed)
    out = np.zeros((size, size), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        out += value_layer(size, base * 2 ** o, rng) * amp
        tot += amp
        amp *= gain
    return out / tot


def voronoi(size, cells, seed=0, jitter=0.9):
    """Retorna (F1, F2, id) de um Voronoi que repete nas bordas."""
    rng = np.random.default_rng(seed)
    pts = (np.arange(cells)[:, None, None] * 0 + 0)
    cx, cy = np.meshgrid(np.arange(cells), np.arange(cells))
    px = (cx + 0.5 + (rng.random((cells, cells)) - 0.5) * jitter) / cells
    py = (cy + 0.5 + (rng.random((cells, cells)) - 0.5) * jitter) / cells
    ids = rng.random((cells, cells)).astype(np.float32)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    f1 = np.full((size, size), 9.0, np.float32)
    f2 = np.full((size, size), 9.0, np.float32)
    idm = np.zeros((size, size), np.float32)
    for j in range(cells):
        for i in range(cells):
            dx = np.abs(x - px[j, i])
            dx = np.minimum(dx, 1 - dx)
            dy = np.abs(y - py[j, i])
            dy = np.minimum(dy, 1 - dy)
            d = np.sqrt(dx * dx + dy * dy) * cells
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            idm = np.where(closer, ids[j, i], idm)
            f1 = np.where(closer, d, f1)
    del pts
    return f1, f2, idm


def warp(img, dx, dy, amount):
    s = img.shape[0]
    y, x = np.mgrid[0:s, 0:s]
    xi = (x + (dx * amount * s).astype(int)) % s
    yi = (y + (dy * amount * s).astype(int)) % s
    return img[yi, xi]


def grad(t, stops):
    """Mapa de cores: stops = [(pos, (r,g,b)), ...] em sRGB 0..1."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,), np.float32)
    for k in range(len(stops) - 1):
        p0, c0 = stops[k]
        p1, c1 = stops[k + 1]
        m = (t >= p0) & (t <= p1)
        f = ((t - p0) / max(p1 - p0, 1e-6))[..., None]
        out = np.where(m[..., None], np.array(c0) * (1 - f) + np.array(c1) * f, out)
    return out


def normal_map(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1)  # convenção OpenGL (Godot)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def save(name, rgb, h=None, strength=4.0, alpha=None):
    os.makedirs(OUT, exist_ok=True)
    arr = np.clip(rgb, 0, 1)
    if alpha is not None:
        arr = np.concatenate([arr, np.clip(alpha, 0, 1)[..., None]], -1)
        Image.fromarray((arr * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + "_albedo.png"))
    else:
        Image.fromarray((arr * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_albedo.png"))
    if h is not None:
        nm = normal_map(h, strength)
        Image.fromarray((nm * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_normal.png"))
    print("textura", name)


# ---------------- materiais ----------------

def grass():
    big = fbm(N, 3, 5, 1)
    mid = fbm(N, 16, 4, 2)
    blades = fbm(N, 128, 2, 3)
    streak = warp(fbm(N, 64, 3, 4), fbm(N, 8, 2, 5) - 0.5, fbm(N, 8, 2, 6) - 0.5, 0.05)
    t = big * 0.5 + mid * 0.3 + blades * 0.2
    col = grad(t, [(0.0, (0.17, 0.25, 0.08)), (0.45, (0.27, 0.38, 0.12)), (0.7, (0.36, 0.45, 0.16)), (1.0, (0.48, 0.5, 0.22))])
    dry = np.clip((fbm(N, 6, 4, 7) - 0.55) * 4, 0, 1)[..., None]
    col = col * (1 - dry * 0.5) + np.array((0.52, 0.47, 0.26)) * dry * 0.5
    col *= (0.82 + streak[..., None] * 0.3)
    save("grass", col, blades * 0.6 + streak * 0.4, 6.0)


def dirt():
    n = fbm(N, 8, 6, 11)
    f1, f2, idm = voronoi(N, 48, 12)
    pebble = np.clip(1.0 - f1 * 1.8, 0, 1) * (idm > 0.55)
    col = grad(n, [(0, (0.22, 0.15, 0.09)), (0.5, (0.36, 0.26, 0.16)), (1, (0.47, 0.37, 0.25))])
    col = col * (1 - pebble[..., None] * 0.6) + np.array((0.5, 0.48, 0.44)) * pebble[..., None] * 0.6
    save("dirt", col, n * 0.5 + pebble * 0.8, 5.0)


def rock():
    n = fbm(N, 4, 7, 21)
    strata = np.sin((np.mgrid[0:N, 0:N][0] / N * 18 + n * 4) * math.pi) * 0.5 + 0.5
    f1, f2, _ = voronoi(N, 5, 22)
    crack = np.clip(1 - (f2 - f1) * 6, 0, 1) ** 3 * 0.45
    lichen = np.clip((fbm(N, 12, 4, 23) - 0.6) * 5, 0, 1)
    t = n * 0.7 + strata * 0.3
    col = grad(t, [(0, (0.25, 0.24, 0.23)), (0.5, (0.42, 0.41, 0.39)), (1, (0.6, 0.58, 0.55))])
    col *= (1 - crack[..., None] * 0.6)
    col = col * (1 - lichen[..., None] * 0.5) + np.array((0.45, 0.48, 0.25)) * lichen[..., None] * 0.5
    save("rock", col, n * 0.6 + strata * 0.2 - crack * 0.5, 8.0)


def sand():
    n = fbm(N, 6, 5, 31)
    y = np.mgrid[0:N, 0:N][0] / N
    ripple = np.sin((y * 40 + fbm(N, 4, 3, 32) * 6) * math.pi) * 0.5 + 0.5
    grain = fbm(N, 256, 1, 33)
    col = grad(n * 0.6 + grain * 0.4, [(0, (0.6, 0.53, 0.38)), (1, (0.8, 0.73, 0.56))])
    save("sand", col, ripple * 0.5 + grain * 0.5, 3.0)


def snow():
    n = fbm(N, 6, 6, 41)
    sparkle = (fbm(N, 256, 1, 42) > 0.8).astype(np.float32)
    col = grad(n, [(0, (0.78, 0.82, 0.9)), (1, (0.96, 0.97, 1.0))]) + sparkle[..., None] * 0.05
    save("snow", col, n, 3.0)


def bark():
    s = N // 2
    y, x = np.mgrid[0:s, 0:s].astype(np.float32) / s
    n = fbm(s, 8, 5, 51)
    # fissuras verticais
    ridges = np.abs(np.sin((x * 10 + fbm(s, 4, 3, 52) * 1.5) * math.pi))
    ridges = warp(ridges, np.zeros_like(n), fbm(s, 4, 2, 53) - 0.5, 0.1)
    h = ridges ** 0.5 * 0.7 + n * 0.3
    col = grad(h, [(0, (0.12, 0.08, 0.05)), (0.6, (0.3, 0.22, 0.15)), (1, (0.42, 0.34, 0.26))])
    moss = np.clip((fbm(s, 6, 4, 54) - 0.62) * 5, 0, 1)[..., None]
    col = col * (1 - moss * 0.6) + np.array((0.25, 0.33, 0.1)) * moss * 0.6
    save("bark", col, h, 10.0)


def leaves():
    """Cacho de folhas com transparência (alpha) para os cartões de folhagem."""
    s = 512
    rng = np.random.default_rng(61)
    alpha = np.zeros((s, s), np.float32)
    col = np.zeros((s, s, 3), np.float32)
    hgt = np.zeros((s, s), np.float32)
    y, x = np.mgrid[0:s, 0:s].astype(np.float32)
    for _ in range(70):
        cx, cy = rng.uniform(60, s - 60), rng.uniform(60, s - 60)
        ang = rng.uniform(0, math.pi * 2)
        L, W = rng.uniform(40, 70), rng.uniform(16, 26)
        dx, dy = x - cx, y - cy
        u = dx * math.cos(ang) + dy * math.sin(ang)
        v = -dx * math.sin(ang) + dy * math.cos(ang)
        t = u / L
        inside = (t > -1) & (t < 1) & (np.abs(v) < W * np.sqrt(np.clip(1 - t * t, 0, 1)) * (1 - 0.3 * t))
        shade = rng.uniform(0.75, 1.15)
        base = np.array((0.16, 0.3, 0.07)) * shade
        vein = np.exp(-np.abs(v) / 1.5) * 0.25
        leaf_col = base[None, None, :] * (0.85 + 0.25 * (1 - np.abs(v) / W))[..., None] + vein[..., None] * np.array((0.2, 0.25, 0.05))
        col = np.where(inside[..., None], leaf_col, col)
        hgt = np.where(inside, 1 - np.abs(v) / W * 0.5 + vein, hgt)
        alpha = np.where(inside, 1.0, alpha)
    # galhinhos
    for _ in range(6):
        x0, y0 = rng.uniform(150, 350), rng.uniform(150, 350)
        a = rng.uniform(0, math.pi * 2)
        for k in range(120):
            px = int(x0 + math.cos(a) * k) % s
            py = int(y0 + math.sin(a) * k) % s
            alpha[max(py - 2, 0):py + 2, max(px - 2, 0):px + 2] = np.maximum(alpha[max(py - 2, 0):py + 2, max(px - 2, 0):px + 2], 0.0)
    save("leaves", col, hgt, 3.0, alpha)


def needles():
    """Ramos de pinheiro: galho no meio e agulhas grossas dos dois lados."""
    from PIL import ImageDraw
    s = 512
    rng = np.random.default_rng(71)
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for row in range(4):
        cy = 64 + row * 128
        for k in range(0, s, 4):
            taper = 0.45 + 0.55 * math.sin(math.pi * k / s)
            for side in (-1, 1):
                L = rng.uniform(38, 58) * taper
                a = rng.uniform(0.5, 1.0)
                ex = k + math.sin(a) * L * 0.6
                ey = cy + side * math.cos(a * 0.4) * L
                g = rng.uniform(0.75, 1.25)
                col = (int(40 * g), int(85 * g), int(45 * g), 255)
                d.line([(k, cy), (ex, ey)], fill=col, width=3)
        d.line([(0, cy), (s, cy)], fill=(70, 48, 30, 255), width=5)
    arr = np.asarray(img).astype(np.float32) / 255.0
    rgb, alpha = arr[..., :3], arr[..., 3]
    save("needles", rgb, alpha * 0.6, 2.0, alpha)


def wood_planks():
    n = fbm(N, 4, 4, 81)
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    planks = 6
    pid = np.floor(y * planks)
    rng = np.random.default_rng(82)
    offs = rng.random(planks)[pid.astype(int)]
    grain = np.sin(((x + offs) * 40 + fbm(N, 8, 3, 83) * 4 + pid * 3) * math.pi) * 0.5 + 0.5
    gap = (np.abs((y * planks) % 1 - 0.0) < 0.025) | (np.abs((y * planks) % 1 - 1.0) < 0.025)
    tone = rng.uniform(0.8, 1.15, planks)[pid.astype(int)]
    col = grad(grain * 0.6 + n * 0.4, [(0, (0.3, 0.19, 0.1)), (1, (0.56, 0.4, 0.24))]) * tone[..., None]
    col = np.where(gap[..., None], col * 0.25, col)
    nails = np.zeros_like(n)
    for cx in (0.06, 0.94):
        d = np.sqrt(((x - cx) * planks) ** 2 + (((y * planks) % 1) - 0.5) ** 2)
        nails = np.maximum(nails, (d < 0.06).astype(np.float32))
    col = np.where(nails[..., None] > 0, np.array((0.25, 0.25, 0.27)), col)
    save("wood_planks", col, grain * 0.3 + n * 0.2 - gap * 1.0 + nails * 0.5, 6.0)


def stone_bricks():
    n = fbm(N, 8, 6, 91)
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / N
    rows = 4
    r = np.floor(y * rows)
    xx = (x * 2 + (r % 2) * 0.5) % 1
    ly = (y * rows) % 1
    mortar = (ly < 0.05) | (ly > 0.95) | (xx < 0.025) | (xx > 0.975)
    rng = np.random.default_rng(92)
    bid = (np.floor((x * 2 + (r % 2) * 0.5)) + r * 7).astype(int) % 64
    tone = rng.uniform(0.8, 1.15, 64)[bid]
    edge = np.minimum(np.minimum(ly, 1 - ly) * 4, np.minimum(xx, 1 - xx) * 8)
    edge = np.clip(edge * 4, 0, 1)
    col = grad(n, [(0, (0.3, 0.29, 0.27)), (1, (0.56, 0.54, 0.5))]) * tone[..., None]
    moss = np.clip((fbm(N, 6, 4, 93) - 0.6) * 4, 0, 1)[..., None]
    col = col * (1 - moss * 0.5) + np.array((0.28, 0.35, 0.12)) * moss * 0.5
    col = np.where(mortar[..., None], np.array((0.2, 0.19, 0.17)), col)
    save("stone_bricks", col, np.where(mortar, 0.0, edge * 0.6 + n * 0.4), 7.0)


def metal():
    n = fbm(N, 8, 6, 101)
    rust = np.clip((fbm(N, 4, 6, 102) - 0.5) * 3, 0, 1)
    scratches = fbm(N, 256, 1, 103)
    col = grad(n * 0.5 + scratches * 0.5, [(0, (0.32, 0.33, 0.35)), (1, (0.55, 0.56, 0.58))])
    col = col * (1 - rust[..., None]) + grad(n, [(0, (0.3, 0.13, 0.05)), (1, (0.55, 0.3, 0.12))]) * rust[..., None]
    save("metal", col, rust * 0.6 + n * 0.3, 4.0)


def ice():
    n = fbm(N, 4, 5, 111)
    f1, f2, _ = voronoi(N, 8, 112)
    crack = np.clip(1 - (f2 - f1) * 10, 0, 1) ** 2
    col = grad(n, [(0, (0.55, 0.75, 0.9)), (1, (0.85, 0.95, 1.0))]) + crack[..., None] * 0.15
    save("ice", col, n * 0.3 + crack * 0.6, 4.0)


def water_normal():
    s = 512
    h = fbm(s, 8, 5, 121) * 0.6 + fbm(s, 16, 4, 122) * 0.4
    nm = normal_map(h, 6.0)
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray((nm * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, "water_normal.png"))
    print("textura water_normal")


if __name__ == "__main__":
    for f in (grass, dirt, rock, sand, snow, bark, leaves, needles, wood_planks, stone_bricks, metal, ice, water_normal):
        f()
