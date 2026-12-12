"""
Gera o modelo 3D do mago no Blender (malha, texturas, esqueleto e animações)
e exporta para assets/characters/wizard/wizard.glb.

Rodar (Blender instalado):
    blender --background --python tools/blender/build_wizard.py
ou com o módulo bpy do Python (pip install bpy):
    python tools/blender/build_wizard.py

Convenções do Blender usadas aqui: Z para cima, o mago olha para -Y,
o lado esquerdo do mago é +X (sufixo .L).
"""
import math
import os
import random

import bpy  # precisa vir antes de bmesh/mathutils
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "characters", "wizard", "wizard.glb"))
TEX = 512
FPS = 30

random.seed(7)
rng = np.random.default_rng(7)


# =====================================================================
# Utilidades
# =====================================================================

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    return scene


def link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def mesh_object(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    return link(bpy.data.objects.new(name, me))


def apply_subsurf(obj, levels=1):
    """Aplica subdivisão sem depender de contexto de UI."""
    mod = obj.modifiers.new("sub", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    obj.modifiers.clear()
    old = obj.data
    obj.data = me
    bpy.data.meshes.remove(old)
    me.name = obj.name
    for p in me.polygons:
        p.use_smooth = True


def value_noise(x, y, seed=0):
    """Ruído suave barato para deformar malhas."""
    return (math.sin(x * 1.7 + seed) * math.cos(y * 2.3 + seed * 1.3)
            + 0.5 * math.sin(x * 3.1 - y * 1.9 + seed * 0.7)) / 1.5


def frame_from_tangent(t):
    t = t.normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.95 else Vector((0, 1, 0))
    n = t.cross(up).normalized()
    b = n.cross(t).normalized()
    return n, b


def add_ring_faces(bm, rings, uv_layer, v_coords, closed_start=False, closed_end=False):
    """Liga anéis de vértices em faces, com UV cilíndrico sem costura esticada."""
    n = len(rings[0])
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            f = bm.faces.new((rings[r][i], rings[r][j], rings[r + 1][j], rings[r + 1][i]))
            us = (i / n, (i + 1) / n, (i + 1) / n, i / n)
            vs = (v_coords[r], v_coords[r], v_coords[r + 1], v_coords[r + 1])
            for loop, u, v in zip(f.loops, us, vs):
                loop[uv_layer].uv = (u, v)
    for ring, flip, on in ((rings[0], True, closed_start), (rings[-1], False, closed_end)):
        if not on:
            continue
        center = sum((v.co for v in ring), Vector()) / n
        c = bm.verts.new(center)
        for i in range(n):
            j = (i + 1) % n
            vs = (ring[j], ring[i], c) if flip else (ring[i], ring[j], c)
            f = bm.faces.new(vs)
            for loop in f.loops:
                loop[uv_layer].uv = (0.5 + (loop.vert.co - center).x, 0.5 + (loop.vert.co - center).y)


def tube(name, points, radii, segments=12, ry_scale=1.0, closed_start=True, closed_end=True,
         displace=None, v_scale=1.0):
    """Tubo ao longo de uma linha de pontos. displace(a, t) -> fator de raio."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings, vcoords = [], []
    length = 0.0
    for k, p in enumerate(points):
        p = Vector(p)
        if k > 0:
            length += (p - Vector(points[k - 1])).length
        t = (Vector(points[min(k + 1, len(points) - 1)]) - Vector(points[max(k - 1, 0)]))
        nrm, bin_ = frame_from_tangent(t)
        ring = []
        tt = k / (len(points) - 1)
        for i in range(segments):
            a = 2 * math.pi * i / segments
            r = radii[k]
            if displace:
                r *= displace(a, tt)
            off = nrm * math.cos(a) * r + bin_ * math.sin(a) * r * ry_scale
            ring.append(bm.verts.new(p + off))
        rings.append(ring)
        vcoords.append(length * v_scale)
    add_ring_faces(bm, rings, uv, vcoords, closed_start, closed_end)
    return mesh_object(name, bm)


def lathe(name, profile, segments=40, displace=None, y_offset=None, closed_end=False):
    """Superfície de revolução. profile: lista de (z, raio_x, raio_y).
    displace(a, z, k) -> deslocamento radial em metros."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings, vcoords = [], []
    zmax = max(p[0] for p in profile)
    for k, (z, rx, ry) in enumerate(profile):
        ring = []
        yo = y_offset(z) if y_offset else 0.0
        for i in range(segments):
            a = 2 * math.pi * i / segments
            d = displace(a, z, k) if displace else 0.0
            x = (rx + d) * math.cos(a)
            y = (ry + d) * math.sin(a) + yo
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
        vcoords.append((zmax - z) * 1.5)
    add_ring_faces(bm, rings, uv, vcoords, closed_start=False, closed_end=closed_end)
    return mesh_object(name, bm)


def ellipsoid(name, center, radii, segs=24, rings=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0, calc_uvs=True)
    for v in bm.verts:
        v.co = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2])) + Vector(center)
    return mesh_object(name, bm)


def join(name, objs):
    ctx = bpy.context
    for o in ctx.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    ctx.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    objs[0].data.name = name
    return objs[0]


def solidify(obj, thickness):
    mod = obj.modifiers.new("solid", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = -1.0
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    obj.modifiers.clear()
    old = obj.data
    obj.data = me
    bpy.data.meshes.remove(old)
    me.name = obj.name


# =====================================================================
# Texturas procedurais (numpy) -> imagens embutidas no .glb
# =====================================================================

def fbm(size, octaves=5, seed=0, base=4):
    """Ruído fractal que repete nas bordas (tileable)."""
    r = np.random.default_rng(seed)
    out = np.zeros((size, size), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        cells = base * (2 ** o)
        grid = r.random((cells, cells)).astype(np.float32)
        # interpolação bilinear com wrap
        xs = np.linspace(0, cells, size, endpoint=False)
        x0 = np.floor(xs).astype(int)
        fx = xs - x0
        fx = fx * fx * (3 - 2 * fx)
        x1 = (x0 + 1) % cells
        g00 = grid[np.ix_(x0, x0)]
        g10 = grid[np.ix_(x1, x0)]
        g01 = grid[np.ix_(x0, x1)]
        g11 = grid[np.ix_(x1, x1)]
        fy = fx[:, None]
        fxx = fx[None, :]
        layer = (g00 * (1 - fy) * (1 - fxx) + g10 * fy * (1 - fxx)
                 + g01 * (1 - fy) * fxx + g11 * fy * fxx)
        out += layer * amp
        total += amp
        amp *= 0.5
    return out / total


def to_image(name, rgb, non_color=False):
    h, w = rgb.shape[:2]
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :3] = np.clip(rgb, 0, 1)
    if not non_color:
        rgba[..., :3] = rgba[..., :3] ** (1.0 / 2.2)  # cores pensadas em linear -> sRGB
    img = bpy.data.images.new(name, w, h, alpha=False, is_data=non_color)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(rgba.ravel())
    img.file_format = "PNG"
    img.pack()
    return img


def normal_from_height(hgt, strength=4.0):
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * strength
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * strength
    n = np.stack([-dx, -dy, np.ones_like(hgt)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def colorize(t, c0, c1):
    c0, c1 = np.array(c0, np.float32), np.array(c1, np.float32)
    return c0[None, None, :] * (1 - t[..., None]) + c1[None, None, :] * t[..., None]


def tex_fabric(name, dark, light, seed):
    n = fbm(TEX, 5, seed)
    y, x = np.mgrid[0:TEX, 0:TEX].astype(np.float32)
    weave = (np.sin(x * math.pi / 2.0) * np.sin(y * math.pi / 2.0)) * 0.5 + 0.5
    hgt = weave * 0.15 + n * 0.6
    col = colorize(np.clip(n * 1.3 - 0.15, 0, 1), dark, light) * (0.92 + weave[..., None] * 0.08)
    return to_image(name + "_albedo", col), to_image(name + "_normal", normal_from_height(hgt, 2.0), True)


def tex_wood(name, seed):
    n = fbm(TEX, 4, seed, base=2)
    y, x = np.mgrid[0:TEX, 0:TEX].astype(np.float32) / TEX
    grain = np.sin((x * 28.0 + n * 6.0) * math.pi) * 0.5 + 0.5
    grain = grain ** 3
    fine = fbm(TEX, 3, seed + 3, base=32)
    t = np.clip(grain * 0.55 + fine * 0.45, 0, 1)
    col = colorize(t, (0.13, 0.075, 0.04), (0.36, 0.22, 0.11))
    return to_image(name + "_albedo", col), to_image(name + "_normal", normal_from_height(grain * 0.6 + fine * 0.4, 3.0), True)


def tex_skin(name, seed):
    n = fbm(TEX, 5, seed, base=8)
    blotch = fbm(TEX, 3, seed + 9, base=3)
    col = colorize(np.clip(n * 0.6 + blotch * 0.5, 0, 1), (0.62, 0.40, 0.31), (0.80, 0.58, 0.47))
    return to_image(name + "_albedo", col), to_image(name + "_normal", normal_from_height(n, 1.5), True)


def tex_hair(name, seed):
    y, x = np.mgrid[0:TEX, 0:TEX].astype(np.float32) / TEX
    n = fbm(TEX, 3, seed, base=4)
    strands = np.sin((x * 90.0 + n * 8.0) * math.pi) * 0.5 + 0.5
    var = fbm(TEX, 4, seed + 1, base=16)
    t = np.clip(strands * 0.6 + var * 0.4, 0, 1)
    col = colorize(t, (0.48, 0.47, 0.46), (0.93, 0.92, 0.90))
    return to_image(name + "_albedo", col), to_image(name + "_normal", normal_from_height(strands, 2.5), True)


def tex_leather(name, seed):
    n = fbm(TEX, 6, seed, base=16)
    col = colorize(np.clip(n * 1.4 - 0.2, 0, 1), (0.09, 0.055, 0.035), (0.27, 0.17, 0.10))
    return to_image(name + "_albedo", col), to_image(name + "_normal", normal_from_height(n, 3.0), True)


def material(name, color=(1, 1, 1), rough=0.8, textures=None, metallic=0.0, emission=None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    if textures:
        alb, nrm = textures
        t1 = nt.nodes.new("ShaderNodeTexImage")
        t1.image = alb
        nt.links.new(t1.outputs["Color"], bsdf.inputs["Base Color"])
        t2 = nt.nodes.new("ShaderNodeTexImage")
        t2.image = nrm
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(t2.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def set_mat(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


# =====================================================================
# Esqueleto
# =====================================================================

BONES = {
    # nome: (cabeça, cauda, pai)
    "hips": ((0, 0, 0.95), (0, 0, 1.06), None),
    "spine": ((0, 0, 1.06), (0, 0.01, 1.24), "hips"),
    "chest": ((0, 0.01, 1.24), (0, 0.0, 1.44), "spine"),
    "neck": ((0, 0.0, 1.44), (0, -0.01, 1.54), "chest"),
    "head": ((0, -0.01, 1.54), (0, -0.01, 1.80), "neck"),
    "shoulder.L": ((0.03, 0.0, 1.41), (0.17, 0.01, 1.42), "chest"),
    "upper_arm.L": ((0.17, 0.01, 1.42), (0.33, 0.03, 1.19), "shoulder.L"),
    "forearm.L": ((0.33, 0.03, 1.19), (0.45, -0.03, 0.98), "upper_arm.L"),
    "hand.L": ((0.45, -0.03, 0.98), (0.49, -0.05, 0.89), "forearm.L"),
    "thigh.L": ((0.1, 0.0, 0.95), (0.11, -0.01, 0.52), "hips"),
    "shin.L": ((0.11, -0.01, 0.52), (0.11, 0.02, 0.09), "thigh.L"),
    "foot.L": ((0.11, 0.02, 0.09), (0.11, -0.13, 0.02), "shin.L"),
}
for _n in list(BONES):
    if _n.endswith(".L"):
        h, t, p = BONES[_n]
        BONES[_n[:-2] + ".R"] = ((-h[0], h[1], h[2]), (-t[0], t[1], t[2]),
                                 p[:-2] + ".R" if p and p.endswith(".L") else p)


def build_armature():
    arm_data = bpy.data.armatures.new("WizardRig")
    arm = link(bpy.data.objects.new("WizardRig", arm_data))
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    for name, (h, t, _p) in BONES.items():
        b = eb.new(name)
        b.head, b.tail = h, t
        b.roll = 0.0
    for name, (_h, _t, p) in BONES.items():
        if p:
            eb[name].parent = eb[p]
            eb[name].use_connect = (Vector(eb[p].tail) - Vector(eb[name].head)).length < 1e-4
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def skin_auto(obj, arm, allowed=None, power=5.0, top=3):
    """Pesos por distância até os ossos (mais robusto que o automático para roupas)."""
    names = allowed or list(BONES.keys())
    segs = {n: (Vector(BONES[n][0]), Vector(BONES[n][1])) for n in names}
    groups = {n: obj.vertex_groups.new(name=n) for n in names}
    for v in obj.data.vertices:
        p = obj.matrix_world @ v.co
        ws = []
        for n, (a, b) in segs.items():
            d = max(seg_dist(p, a, b), 0.01)
            ws.append((1.0 / d ** power, n))
        ws.sort(reverse=True)
        ws = ws[:top]
        s = sum(w for w, _ in ws)
        for w, n in ws:
            if w / s > 0.02:
                groups[n].add([v.index], w / s, "REPLACE")
    bind(obj, arm)


def soften_robe_legs(robe):
    """A saia do manto segue o quadril e só um pouco as coxas (não "infla" ao andar)."""
    vg = robe.vertex_groups
    gl, gr = vg.new(name="thigh.L"), vg.new(name="thigh.R")
    for v in robe.data.vertices:
        z = v.co.z
        if z > 0.95:
            continue
        depth = min(1.0, (0.95 - z) / 0.5)
        side = max(-1.0, min(1.0, v.co.x / 0.15))
        wl = 0.35 * depth * max(0.0, side)
        wr = 0.35 * depth * max(0.0, -side)
        keep = 1.0 - wl - wr
        for g in v.groups:
            g.weight *= keep
        if wl > 0.01:
            gl.add([v.index], wl, "REPLACE")
        if wr > 0.01:
            gr.add([v.index], wr, "REPLACE")


def skin_rigid(obj, arm, bone):
    g = obj.vertex_groups.new(name=bone)
    g.add([v.index for v in obj.data.vertices], 1.0, "REPLACE")
    bind(obj, arm)


def bind(obj, arm):
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    obj.parent = arm


# =====================================================================
# Modelagem
# =====================================================================

def robe_folds(a, z, k):
    """Dobras de tecido: mais fortes perto da barra, com variação irregular."""
    depth = max(0.0, (1.0 - z) / 1.0)  # 0 na cintura, ~1 na barra
    folds = (math.sin(a * 9 + 0.6 * math.sin(a * 3 + 1.0)) * 0.6
             + math.sin(a * 17 + 2.0) * 0.25
             + value_noise(a * 3.0, z * 4.0, 3) * 0.35)
    return folds * 0.022 * depth ** 1.2 + 0.004 * value_noise(a * 6, z * 9, 1)


def build_robe():
    # z, raio_x, raio_y (o manto é mais largo dos lados que na frente)
    profile = [
        (1.53, 0.075, 0.07), (1.50, 0.10, 0.085), (1.46, 0.17, 0.11), (1.42, 0.215, 0.125),
        (1.36, 0.215, 0.135), (1.28, 0.20, 0.14), (1.18, 0.185, 0.135), (1.08, 0.17, 0.125),
        (1.02, 0.168, 0.125), (0.95, 0.19, 0.15), (0.85, 0.22, 0.18), (0.72, 0.25, 0.21),
        (0.58, 0.28, 0.24), (0.44, 0.31, 0.27), (0.30, 0.335, 0.30), (0.18, 0.355, 0.32),
        (0.08, 0.37, 0.335), (0.04, 0.372, 0.338),
    ]
    # barra irregular: varia a altura dos últimos anéis
    robe = lathe("Robe", profile, segments=48, displace=robe_folds,
                 y_offset=lambda z: 0.015 if z < 1.0 else 0.0)
    for v in robe.data.vertices:
        if v.co.z < 0.1:
            a = math.atan2(v.co.y, v.co.x)
            v.co.z += 0.03 * value_noise(a * 4, 0.0, 5) + (0.03 if v.co.y < 0 else 0.0)
    solidify(robe, 0.012)
    apply_subsurf(robe, 1)
    return robe


def build_mantle():
    """Pequena capa sobre os ombros (gola de pelerine)."""
    profile = [(1.52, 0.09, 0.085), (1.47, 0.18, 0.13), (1.42, 0.245, 0.16),
               (1.36, 0.27, 0.18), (1.30, 0.285, 0.19), (1.25, 0.29, 0.195)]

    def folds(a, z, k):
        return (math.sin(a * 7 + 1.0) * 0.5 + value_noise(a * 2.0, z, 9) * 0.5) * 0.012 * (1.5 - z) * 3

    m = lathe("Mantle", profile, segments=40, displace=folds)
    solidify(m, 0.01)
    apply_subsurf(m, 1)
    return m


def build_sleeve(side):
    s = 1 if side == "L" else -1
    sh = Vector(BONES["upper_arm." + side][0])
    el = Vector(BONES["forearm." + side][0])
    wr = Vector(BONES["hand." + side][0])
    pts = [sh + (sh - el).normalized() * 0.03, sh.lerp(el, 0.5), el, el.lerp(wr, 0.5), wr + (wr - el).normalized() * 0.02]
    radii = [0.075, 0.07, 0.075, 0.095, 0.125]

    def folds(a, t):
        return 1.0 + 0.12 * math.sin(a * 6 + t * 5 + s) * t + 0.05 * value_noise(a * 3, t * 6, 2)

    sl = tube("Sleeve." + side, [tuple(p) for p in pts], radii, segments=20,
              closed_start=False, closed_end=False, displace=folds)
    solidify(sl, 0.01)
    apply_subsurf(sl, 1)
    return sl


def build_belt():
    profile = [(1.065, 0.176, 0.133), (1.035, 0.176, 0.133), (1.005, 0.176, 0.133)]
    belt = lathe("Belt", profile, segments=48, closed_end=False)
    solidify(belt, 0.012)
    buckle = ellipsoid("Buckle", (0, -0.14, 1.035), (0.035, 0.012, 0.03), 16, 10)
    return belt, buckle


def build_head():
    head = ellipsoid("Head", (0, -0.015, 1.665), (0.083, 0.098, 0.112), 32, 24)
    hc = Vector((0, -0.015, 1.665))
    for v in head.data.vertices:
        d = v.co - hc
        # queixo e maxilar mais estreitos, testa levemente mais larga
        if d.z < -0.02:
            f = 1.0 - min(1.0, (-d.z - 0.02) / 0.09) * 0.25
            v.co.x = hc.x + d.x * f
        # órbitas dos olhos
        for ex in (-0.033, 0.033):
            e = Vector((ex, -0.095, 1.675))
            dd = (v.co - e).length
            if dd < 0.03:
                v.co.y += (0.03 - dd) * 0.35
        # sobrancelha saliente
        if 0.015 < d.z < 0.035 and d.y < -0.07:
            v.co.y -= 0.006
    apply_subsurf(head, 1)
    nose = tube("Nose", [(0, -0.098, 1.685), (0, -0.112, 1.66), (0, -0.122, 1.635), (0, -0.115, 1.625)],
                [0.012, 0.015, 0.017, 0.01], segments=12, ry_scale=1.1)
    ears = [ellipsoid("Ear", (s * 0.085, 0.0, 1.66), (0.012, 0.025, 0.032), 12, 10) for s in (-1, 1)]
    parts = [head, nose] + ears
    return join("Head", parts)


def build_eyes():
    whites, irises = [], []
    for s in (-1, 1):
        whites.append(ellipsoid("EyeW", (s * 0.033, -0.083, 1.676), (0.014, 0.012, 0.012), 16, 12))
        irises.append(ellipsoid("EyeI", (s * 0.033, -0.0945, 1.676), (0.0075, 0.003, 0.0075), 12, 8))
    return join("EyeWhites", whites), join("Irises", irises)


def build_beard():
    """Barba longa: anéis elípticos que descem do queixo, com mechas."""
    rings = []
    n = 14
    for k in range(n):
        t = k / (n - 1)
        z = 1.64 - t * 0.42
        cy = -0.075 - math.sin(t * math.pi * 0.9) * 0.05 - t * 0.02
        rx = 0.072 * (1.0 - t ** 1.4) + 0.008
        ry = 0.045 * (1.0 - t ** 1.2) + 0.006
        rings.append((z, rx, ry, cy, t))
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    segs = 28
    vr, vc = [], []
    for z, rx, ry, cy, t in rings:
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            clump = 1.0 + 0.16 * math.sin(a * 11 + t * 3) + 0.08 * value_noise(a * 5, t * 7, 4)
            zz = z - (0.025 * (0.5 + 0.5 * math.sin(a * 7)) if t > 0.9 else 0.0)
            ring.append(bm.verts.new((rx * clump * math.cos(a), cy + ry * clump * math.sin(a), zz)))
        vr.append(ring)
        vc.append(t * 2)
    add_ring_faces(bm, vr, uv, vc, closed_start=True, closed_end=True)
    beard = mesh_object("Beard", bm)
    apply_subsurf(beard, 1)
    # bigode
    mus = []
    for s in (-1, 1):
        mus.append(tube("Mustache", [(s * 0.005, -0.118, 1.622), (s * 0.03, -0.112, 1.612),
                                     (s * 0.055, -0.098, 1.595), (s * 0.07, -0.085, 1.565)],
                        [0.009, 0.013, 0.011, 0.004], segments=10))
    brows = []
    for s in (-1, 1):
        brows.append(tube("Brow", [(s * 0.015, -0.1, 1.695), (s * 0.035, -0.103, 1.7), (s * 0.058, -0.095, 1.697)],
                          [0.006, 0.008, 0.005], segments=8))
    # cabelo comprido saindo de baixo do chapéu nas costas
    hair = lathe("Hair", [(1.72, 0.09, 0.1), (1.66, 0.095, 0.105), (1.58, 0.09, 0.095), (1.52, 0.085, 0.08)],
                 segments=28, displace=lambda a, z, k: 0.006 * math.sin(a * 13) if math.sin(a) > -0.3 else -0.02,
                 y_offset=lambda z: 0.01)
    return join("Beard", [beard] + mus + brows + [hair])


def build_hat():
    # aba larga e levemente caída nas pontas, ondulada
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    segs = 48
    radii = [0.085, 0.13, 0.2, 0.27, 0.33, 0.36]
    rings = []
    for k, r in enumerate(radii):
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            rr = r * (1.0 + 0.04 * value_noise(a * 3, k, 8) * (k / 5))
            droop = -0.07 * ((r - 0.085) / 0.275) ** 2 + 0.012 * math.sin(a * 3) * (k / 5)
            ring.append(bm.verts.new((rr * math.cos(a), 0.01 + rr * math.sin(a) * 0.95, 1.755 + droop)))
        rings.append(ring)
    add_ring_faces(bm, rings, uv, [r * 2 for r in radii])
    brim = mesh_object("HatBrim", bm)
    solidify(brim, 0.012)
    apply_subsurf(brim, 1)

    # copa cônica, dobrada para trás na ponta
    pts, rad = [], []
    n = 16
    for k in range(n):
        t = k / (n - 1)
        bend = t ** 2.2
        pts.append((0.0, 0.01 + bend * 0.2, 1.75 + t * 0.48 - bend * 0.12))
        rad.append(0.125 * (1 - t) ** 0.9 + 0.006)

    def dents(a, t):
        return 1.0 + 0.06 * math.sin(a * 3 + t * 9) * t + 0.03 * value_noise(a * 2, t * 5, 6)

    crown = tube("HatCrown", pts, rad, segments=28, closed_start=False, closed_end=True, displace=dents)
    apply_subsurf(crown, 1)
    band = lathe("HatBand", [(1.80, 0.118, 0.118), (1.765, 0.126, 0.126)], segments=40,
                 y_offset=lambda z: 0.012)
    solidify(band, 0.006)
    return join("Hat", [brim, crown]), band


def build_hand(side):
    s = 1 if side == "L" else -1
    w = Vector(BONES["hand." + side][0])
    d = (Vector(BONES["hand." + side][1]) - w).normalized()
    side_v = Vector((s, 0, 0))
    fwd = Vector((0, -1, 0))
    parts = [ellipsoid("Palm", tuple(w + d * 0.045), (0.032, 0.022, 0.045), 16, 12)]
    grip = 1.0 if side == "R" else 0.55  # mão direita fechada no cajado
    for i in range(4):
        base = w + d * 0.085 + fwd * (-0.012 + i * 0.0) + side_v * 0.0 + Vector((0, -0.018 + i * 0.012, 0))
        seg = 0.024 - i * 0.002
        p0 = base
        p1 = p0 + d * seg
        p2 = p1 + (d * (1 - grip) + side_v * -grip * 0.7 + fwd * 0.0).normalized() * seg * 0.85
        p3 = p2 + (side_v * -grip + Vector((0, 0, 1)) * grip * 0.3 + d * (1 - grip)).normalized() * seg * 0.7
        parts.append(tube("Finger", [tuple(p0), tuple(p1), tuple(p2), tuple(p3)],
                          [0.0085, 0.008, 0.0075, 0.0065], segments=8))
    t0 = w + d * 0.035 + fwd * 0.02 + side_v * -0.01
    t1 = t0 + (fwd + d * 0.6).normalized() * 0.03
    t2 = t1 + (fwd * 0.5 + d + side_v * -grip * 0.5).normalized() * 0.025
    parts.append(tube("Thumb", [tuple(t0), tuple(t1), tuple(t2)], [0.011, 0.009, 0.007], segments=8))
    hand = join("Hand." + side, parts)
    apply_subsurf(hand, 1)
    return hand


def build_boots():
    boots = []
    for s in (-1, 1):
        x = s * 0.11
        pts = [(x, 0.03, 0.17), (x, 0.02, 0.09), (x, -0.02, 0.05), (x, -0.09, 0.035), (x, -0.14, 0.04)]
        rad = [0.05, 0.05, 0.05, 0.045, 0.02]
        b = tube("Boot", pts, rad, segments=16, ry_scale=0.75)
        for v in b.data.vertices:
            v.co.z = max(v.co.z, 0.0)
        boots.append(b)
    j = join("Boots", boots)
    apply_subsurf(j, 1)
    return j


def build_staff():
    """Cajado retorcido com três garras segurando o cristal."""
    hx, hy = -0.475, -0.045  # passa pela mão direita
    pts, rad = [], []
    n = 30
    for k in range(n):
        t = k / (n - 1)
        z = -0.02 + t * 1.82
        pts.append((hx + 0.012 * math.sin(t * 9) + 0.02 * t * t, hy + 0.01 * math.cos(t * 7), z))
        rad.append(0.019 + 0.004 * t + 0.004 * max(0, math.sin(t * 23)) * (1 - t))

    def knots(a, t):
        return 1.0 + 0.12 * value_noise(a * 2.0, t * 30.0, 11)

    shaft = tube("StaffShaft", pts, rad, segments=12, displace=knots, v_scale=3.0)
    top = Vector(pts[-1])
    prongs = []
    for i in range(3):
        a = 2 * math.pi * i / 3
        out = Vector((math.cos(a), math.sin(a), 0))
        p = [top, top + out * 0.03 + Vector((0, 0, 0.05)), top + out * 0.05 + Vector((0, 0, 0.11)),
             top + out * 0.025 + Vector((0, 0, 0.17))]
        prongs.append(tube("Prong", [tuple(q) for q in p], [0.014, 0.011, 0.008, 0.003], segments=8))
    staff = join("Staff", [shaft] + prongs)
    apply_subsurf(staff, 1)
    orb_c = top + Vector((0, 0, 0.1))
    orb = ellipsoid("Orb", tuple(orb_c), (0.042, 0.042, 0.05), 20, 14)
    # cristal facetado: achata alguns vértices
    for v in orb.data.vertices:
        v.co = orb_c + (v.co - orb_c) * (1.0 + 0.12 * value_noise(v.co.x * 80, v.co.z * 80, 2))
    for p in orb.data.polygons:
        p.use_smooth = False
    return staff, orb


# =====================================================================
# Animações
# =====================================================================
# Ângulos em radianos, nos eixos do Blender (X = esquerda do mago, -Y = frente, Z = cima).
# Regra prática: rotação +X inclina para FRENTE ossos que apontam para cima (coluna)
# e joga para TRÁS ossos que apontam para baixo (pernas, braços).

def pose_rot(arm, bone, euler_xyz):
    """Rotação em eixos da armadura, aplicada relativa à pose de descanso do osso."""
    pb = arm.pose.bones[bone]
    rest = arm.data.bones[bone].matrix_local.to_3x3()
    r = Matrix.Rotation(euler_xyz[2], 3, "Z") @ Matrix.Rotation(euler_xyz[1], 3, "Y") @ Matrix.Rotation(euler_xyz[0], 3, "X")
    pb.rotation_mode = "QUATERNION"
    pb.rotation_quaternion = (rest.inverted() @ r @ rest).to_quaternion()


def pose_loc(arm, bone, offset):
    pb = arm.pose.bones[bone]
    rest = arm.data.bones[bone].matrix_local.to_3x3()
    pb.location = rest.inverted() @ Vector(offset)


def clear_pose(arm):
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()


# Pose base: braços mais junto ao corpo, cotovelo direito dobrado segurando o cajado.
BASE = {
    "upper_arm.L": (0.05, 0.32, 0.0),
    "forearm.L": (-0.25, 0.0, 0.0),
    "upper_arm.R": (-0.1, -0.28, 0.0),
    "forearm.R": (-0.55, 0.0, 0.1),
    "hand.R": (0.5, 0.0, 0.0),  # compensa braço+antebraço: cajado quase em pé
}
STAFF_BASE_TILT = -0.15  # inclinação do cajado na pose base (negativo = topo para frente)


def key_pose(arm, frame, pose, loc=None):
    clear_pose(arm)
    merged = dict(BASE)
    for k, v in pose.items():
        b = merged.get(k, (0, 0, 0))
        merged[k] = (b[0] + v[0], b[1] + v[1], b[2] + v[2])
    for bone, e in merged.items():
        pose_rot(arm, bone, e)
    for bone, off in (loc or {}).items():
        pose_loc(arm, bone, off)
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)


def new_action(arm, name):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act
    return act


def push_to_nla(arm, act):
    track = arm.animation_data.nla_tracks.new()
    track.name = act.name
    track.strips.new(act.name, int(act.frame_range[0]), act)
    arm.animation_data.action = None


def anim_idle(arm):
    act = new_action(arm, "Idle")
    for f in range(0, 61, 15):
        b = math.sin(f / 60 * 2 * math.pi)
        key_pose(arm, f, {
            "spine": (0.02 * b, 0, 0), "chest": (-0.025 * b, 0, 0),
            "head": (0.03 * b, 0.0, 0.04 * math.sin(f / 60 * 4 * math.pi)),
            "upper_arm.L": (0.03 * b, 0.02 * b, 0),
        }, {"hips": (0, 0, -0.004 * b)})
    return act


def cycle(arm, name, length, amp_leg, amp_knee, amp_arm, lean, bob, twist):
    act = new_action(arm, name)
    steps = 8
    for i in range(steps + 1):
        f = round(length * i / steps)
        ph = 2 * math.pi * i / steps
        s = math.sin(ph)
        kl = max(0.0, -math.sin(ph - 0.9)) * amp_knee + 0.08
        kr = max(0.0, math.sin(ph - 0.9)) * amp_knee + 0.08
        key_pose(arm, f, {
            "thigh.L": (-s * amp_leg, 0, 0), "shin.L": (kl, 0, 0), "foot.L": (-kl * 0.3, 0, 0),
            "thigh.R": (s * amp_leg, 0, 0), "shin.R": (kr, 0, 0), "foot.R": (-kr * 0.3, 0, 0),
            "upper_arm.L": (s * amp_arm, 0, 0), "forearm.L": (-abs(s) * amp_arm * 0.4, 0, 0),
            "upper_arm.R": (-s * amp_arm * 0.4, 0, 0),
            "spine": (lean, 0, s * twist), "chest": (lean * 0.5, 0, -s * twist * 1.4),
            "head": (-lean * 0.8, 0, s * twist * 0.5),
            "hips": (0, 0, -s * twist * 0.6),
        }, {"hips": (0, 0, -bob + abs(math.cos(ph)) * bob)})
    return act


def anim_jump(arm):
    act = new_action(arm, "Jump")
    for f, k in ((0, 0.0), (6, 1.0), (14, 1.0)):
        key_pose(arm, f, {
            "thigh.L": (-0.9 * k, 0, 0), "shin.L": (1.2 * k, 0, 0),
            "thigh.R": (-0.25 * k, 0, 0), "shin.R": (0.6 * k, 0, 0),
            "upper_arm.L": (-0.3 * k, -0.5 * k, 0), "spine": (0.1 * k, 0, 0),
        })
    return act


def anim_fall(arm):
    act = new_action(arm, "Fall")
    for f, w in ((0, 0.0), (10, 1.0), (20, 0.0)):
        key_pose(arm, f, {
            "thigh.L": (-0.35, 0, 0.05), "shin.L": (0.55 + 0.1 * w, 0, 0),
            "thigh.R": (-0.1, 0, -0.05), "shin.R": (0.35 - 0.1 * w, 0, 0),
            "upper_arm.L": (-0.2, -0.9 - 0.1 * w, 0), "forearm.L": (-0.3, 0, 0),
            "spine": (-0.05, 0, 0), "head": (-0.15, 0, 0),
        })
    return act


def anim_cast(arm):
    """Ergue o cajado acima da cabeça e aponta o cristal para frente."""
    act = new_action(arm, "Cast")
    # quadro, levantar, golpe, inclinação desejada do cajado
    keys = [
        (0, 0.0, 0.0, STAFF_BASE_TILT), (5, 1.0, 0.0, 0.15), (9, 0.6, 1.0, -1.1),
        (14, 0.2, 0.7, -0.8), (20, 0.0, 0.0, STAFF_BASE_TILT),
    ]
    for f, up, thrust, tilt in keys:
        ua = -0.9 * up - 0.9 * thrust
        fa = -0.5 * up + 0.35 * thrust
        chain = (BASE["upper_arm.R"][0] + ua) + (BASE["forearm.R"][0] + fa)
        hand = tilt - chain - BASE["hand.R"][0]
        key_pose(arm, f, {
            "upper_arm.R": (ua, -0.2 * up, 0.0),
            "forearm.R": (fa, 0, 0),
            "hand.R": (hand, 0, 0),
            "upper_arm.L": (-0.9 * thrust, -0.2 * thrust, 0), "forearm.L": (-0.2 * thrust, 0, 0),
            "chest": (-0.08 * up + 0.12 * thrust, 0, 0.25 * up - 0.2 * thrust),
            "spine": (0.05 * thrust, 0, 0),
            "thigh.R": (0.15 * thrust, 0, 0), "thigh.L": (-0.2 * thrust, 0, 0), "shin.R": (0.1 * thrust, 0, 0),
        })
    return act


def anim_hold(arm):
    """Telecinese: mão esquerda estendida, tremendo de esforço."""
    act = new_action(arm, "Hold")
    for i, f in enumerate(range(0, 25, 4)):
        tr = 0.03 * math.sin(i * 2.3)
        key_pose(arm, f, {
            "upper_arm.L": (-1.45 + tr, -0.35, 0.0), "forearm.L": (0.05, 0, 0), "hand.L": (-0.4, 0, tr),
            "chest": (0.05, 0, 0.18), "spine": (0.03, 0, 0), "head": (-0.05, 0, -0.1),
            "thigh.L": (-0.2, 0, 0), "thigh.R": (0.15, 0, 0), "shin.R": (0.15, 0, 0),
        })
    return act


def anim_dash(arm):
    act = new_action(arm, "Dash")
    for f in (0, 10):
        key_pose(arm, f, {
            "spine": (0.35, 0, 0), "chest": (0.15, 0, 0), "head": (-0.35, 0, 0),
            "upper_arm.L": (0.7, 0.0, 0), "upper_arm.R": (0.5, 0.0, 0),
            "thigh.L": (-0.7, 0, 0), "shin.L": (0.9, 0, 0), "thigh.R": (0.5, 0, 0), "shin.R": (0.8, 0, 0),
        })
    return act


def anim_land(arm):
    act = new_action(arm, "Land")
    for f, k in ((0, 1.0), (4, 1.0), (12, 0.0)):
        key_pose(arm, f, {
            "thigh.L": (-0.7 * k, 0, 0), "shin.L": (1.2 * k, 0, 0), "foot.L": (-0.5 * k, 0, 0),
            "thigh.R": (-0.6 * k, 0, 0), "shin.R": (1.1 * k, 0, 0), "foot.R": (-0.5 * k, 0, 0),
            "spine": (0.25 * k, 0, 0), "upper_arm.L": (-0.2 * k, -0.4 * k, 0),
        }, {"hips": (0, 0, -0.2 * k)})
    return act


# =====================================================================
# Montagem
# =====================================================================

def build_all():
    reset_scene()
    arm = build_armature()

    robe_tex = tex_fabric("robe", (0.07, 0.06, 0.20), (0.20, 0.17, 0.45), 1)
    mantle_tex = tex_fabric("mantle", (0.05, 0.04, 0.13), (0.14, 0.11, 0.30), 2)
    hat_tex = tex_fabric("hat", (0.05, 0.04, 0.12), (0.16, 0.12, 0.32), 3)
    wood_tex = tex_wood("wood", 4)
    skin_tex = tex_skin("skin", 5)
    hair_tex = tex_hair("hair", 6)
    leather_tex = tex_leather("leather", 7)

    m_robe = material("Robe", rough=0.9, textures=robe_tex)
    m_mantle = material("Mantle", rough=0.9, textures=mantle_tex)
    m_hat = material("Hat", rough=0.95, textures=hat_tex)
    m_wood = material("Wood", rough=0.7, textures=wood_tex)
    m_skin = material("Skin", rough=0.55, textures=skin_tex)
    m_hair = material("Hair", rough=0.6, textures=hair_tex)
    m_leather = material("Leather", rough=0.6, textures=leather_tex)
    m_gold = material("Gold", color=(0.75, 0.55, 0.2), rough=0.35, metallic=1.0)
    m_eye = material("EyeWhite", color=(0.85, 0.83, 0.8), rough=0.2)
    m_iris = material("Iris", color=(0.12, 0.22, 0.32), rough=0.1)
    m_orb = material("Orb", color=(1.0, 0.6, 0.2), rough=0.05, emission=(1.0, 0.5, 0.15))

    robe = build_robe(); set_mat(robe, m_robe)
    skin_auto(robe, arm, ["hips", "spine", "chest", "neck", "shoulder.L", "shoulder.R",
                          "upper_arm.L", "upper_arm.R"], power=4.0)
    soften_robe_legs(robe)
    mantle = build_mantle(); set_mat(mantle, m_mantle)
    skin_auto(mantle, arm, ["chest", "neck", "shoulder.L", "shoulder.R", "upper_arm.L", "upper_arm.R"], power=6.0)
    for side in ("L", "R"):
        sl = build_sleeve(side); set_mat(sl, m_robe)
        skin_auto(sl, arm, ["chest", "shoulder." + side, "upper_arm." + side, "forearm." + side, "hand." + side], power=6.0, top=2)
        hand = build_hand(side); set_mat(hand, m_skin); skin_rigid(hand, arm, "hand." + side)
    belt, buckle = build_belt(); set_mat(belt, m_leather); set_mat(buckle, m_gold)
    skin_rigid(belt, arm, "spine"); skin_rigid(buckle, arm, "spine")
    head = build_head(); set_mat(head, m_skin); skin_rigid(head, arm, "head")
    whites, irises = build_eyes(); set_mat(whites, m_eye); set_mat(irises, m_iris)
    skin_rigid(whites, arm, "head"); skin_rigid(irises, arm, "head")
    beard = build_beard(); set_mat(beard, m_hair); skin_rigid(beard, arm, "head")
    hat, band = build_hat(); set_mat(hat, m_hat); set_mat(band, m_gold)
    skin_rigid(hat, arm, "head"); skin_rigid(band, arm, "head")
    boots = build_boots(); set_mat(boots, m_leather)
    skin_auto(boots, arm, ["shin.L", "shin.R", "foot.L", "foot.R"], power=8.0, top=1)
    staff, orb = build_staff(); set_mat(staff, m_wood); set_mat(orb, m_orb)
    skin_rigid(staff, arm, "hand.R"); skin_rigid(orb, arm, "hand.R")

    acts = [
        anim_idle(arm),
        cycle(arm, "Walk", 32, 0.36, 0.65, 0.35, 0.04, 0.025, 0.06),
        cycle(arm, "Run", 20, 0.6, 1.1, 0.7, 0.22, 0.05, 0.12),
        anim_jump(arm), anim_fall(arm), anim_land(arm),
        anim_cast(arm), anim_hold(arm), anim_dash(arm),
    ]
    for a in acts:
        push_to_nla(arm, a)
    clear_pose(arm)
    return arm


def main():
    build_all()

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT,
        export_format="GLB",
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_force_sampling=True,
        export_frame_range=False,
        export_def_bones=False,
        export_yup=True,
    )
    print("Exportado:", OUT)


if __name__ == "__main__":
    main()
