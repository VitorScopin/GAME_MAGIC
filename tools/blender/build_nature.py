"""
Gera árvores, arbustos e pedras no Blender e exporta para assets/nature/*.glb.
Rodar: blender --background --python tools/blender/build_nature.py
   ou: python tools/blender/build_nature.py   (com o módulo bpy)

Cada árvore tem dois objetos: "Trunk" (tronco e galhos) e "Leaves" (cartões de folhas).
Os materiais são aplicados no Godot (scripts/nature.gd), com vento e efeitos de magia.
"""
import math
import os
import random

import bpy  # precisa vir antes de bmesh/mathutils
import bmesh
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "nature"))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def to_object(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def frame(t):
    t = t.normalized()
    up = Vector((0, 0, 1)) if abs(t.z) < 0.95 else Vector((1, 0, 0))
    n = t.cross(up).normalized()
    return n, t.cross(n).normalized()


def add_branch(bm, uv, pts, radii, segs=8, v_scale=0.5):
    """Tubo com UV (u em volta, v ao longo) para a casca repetir certinho."""
    rings, vs = [], []
    length = 0.0
    for k, p in enumerate(pts):
        if k:
            length += (p - pts[k - 1]).length
        t = pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]
        n, b = frame(t)
        ring = [bm.verts.new(p + (n * math.cos(a) + b * math.sin(a)) * radii[k])
                for a in (2 * math.pi * i / segs for i in range(segs))]
        rings.append(ring)
        vs.append(length * v_scale)
    for r in range(len(rings) - 1):
        for i in range(segs):
            j = (i + 1) % segs
            f = bm.faces.new((rings[r][i], rings[r][j], rings[r + 1][j], rings[r + 1][i]))
            for loop, u, v in zip(f.loops, (i / segs, (i + 1) / segs, (i + 1) / segs, i / segs),
                                  (vs[r], vs[r], vs[r + 1], vs[r + 1])):
                loop[uv].uv = (u, v)
            f.smooth = True
    tip = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1])
    for i in range(segs):
        f = bm.faces.new((rings[-1][i], rings[-1][(i + 1) % segs], tip))
        f.smooth = True


def curve(start, direction, length, steps, gravity=0.0, wobble=0.15, seed=0):
    pts = [start.copy()]
    d = direction.normalized()
    seg = length / steps
    for k in range(steps):
        n = noise.noise_vector(pts[-1] * 0.7 + Vector((seed, seed * 2, 0)))
        d = (d + n * wobble + Vector((0, 0, -gravity))).normalized()
        pts.append(pts[-1] + d * seg)
    return pts


def leaf_cards(bm, uv, centers, size_range, canopy_center, rnd, flat=False, along=None):
    """Cartões de folha. As normais apontam para fora da copa (luz suave, sem cara de plano)."""
    normals = {}
    for entry in centers:
        c, s = entry[0], entry[1]
        ax = entry[2] if len(entry) > 2 else None
        count = 1 if ax is not None else rnd.randint(3, 5)
        for _ in range(count):
            size = rnd.uniform(*size_range) * s
            if ax is not None:
                side = ax.cross(Vector((0, 0, 1))).normalized()
                if side.length < 0.1:
                    side = Vector((1, 0, 0))
                tilt = Matrix.Rotation(rnd.uniform(-0.35, 0.35), 3, ax)
                u_axis = ax * size
                v_axis = (tilt @ side) * size * 0.75
            elif flat:
                a = rnd.uniform(0, math.pi * 2)
                u_axis = Vector((math.cos(a), math.sin(a), 0)) * size
                v_axis = Vector((-math.sin(a), math.cos(a), rnd.uniform(-0.3, 0.3))) * size
            else:
                rot = Matrix.Rotation(rnd.uniform(0, 6.28), 3, "Z") @ Matrix.Rotation(rnd.uniform(-1.2, 1.2), 3, "X")
                u_axis = rot @ Vector((size, 0, 0))
                v_axis = rot @ Vector((0, size, 0))
            o = c + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.2, 0.2))) * s
            if ax is not None:
                o = c
                quad = [o - v_axis, o + u_axis - v_axis, o + u_axis + v_axis, o + v_axis]
            else:
                quad = [o - u_axis * 0.5 - v_axis * 0.5, o + u_axis * 0.5 - v_axis * 0.5,
                        o + u_axis * 0.5 + v_axis * 0.5, o - u_axis * 0.5 + v_axis * 0.5]
            vs = [bm.verts.new(p) for p in quad]
            f = bm.faces.new(vs)
            f.smooth = True
            for loop, uvc in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                loop[uv].uv = uvc
            for v in vs:
                out = (v.co - canopy_center)
                out.z *= 0.6
                normals[v] = (out.normalized() + Vector((0, 0, 0.35))).normalized()
    return normals


def finish_leaves(obj, normals_by_co):
    me = obj.data
    custom = []
    for loop in me.loops:
        co = me.vertices[loop.vertex_index].co
        custom.append(normals_by_co.get(loop.vertex_index, Vector((0, 0, 1))))
    me.normals_split_custom_set(custom)


def build_oak(name, seed):
    rnd = random.Random(seed)
    h = rnd.uniform(5.5, 7.5)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    trunk = curve(Vector((0, 0, -0.3)), Vector((rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), 1)), h, 10, wobble=0.08, seed=seed)
    tr = [0.38 * (1 - k / 11) ** 0.8 + 0.05 for k in range(len(trunk))]
    tr[0] *= 1.35
    add_branch(bm, uv, trunk, tr, 10)
    ends = []
    for b in range(rnd.randint(6, 8)):
        t = rnd.uniform(0.45, 0.85)
        k = int(t * (len(trunk) - 1))
        a = b / 7 * math.pi * 2 + rnd.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), rnd.uniform(0.5, 1.1)))
        L = rnd.uniform(2.0, 3.2) * (1.15 - t * 0.5)
        br = curve(trunk[k], d, L, 5, gravity=0.04, wobble=0.25, seed=seed + b)
        add_branch(bm, uv, br, [tr[k] * 0.55 * (1 - i / 6) + 0.025 for i in range(len(br))], 6)
        for s in range(2):
            kk = rnd.randint(2, len(br) - 2)
            d2 = (br[kk] - br[kk - 1]).normalized() + Vector((rnd.uniform(-0.8, 0.8), rnd.uniform(-0.8, 0.8), 0.4))
            sub = curve(br[kk], d2, L * 0.5, 3, wobble=0.3, seed=seed + b * 10 + s)
            add_branch(bm, uv, sub, [0.05 * (1 - i / 4) + 0.015 for i in range(len(sub))], 5)
            ends += sub[1:]
        ends += br[2:]
    ends += trunk[-3:]
    trunk_obj = to_object("Trunk", bm)

    lb = bmesh.new()
    luv = lb.loops.layers.uv.new("UVMap")
    center = sum(ends, Vector()) / len(ends) + Vector((0, 0, 0.3))
    centers = [(p, 1.0) for p in ends]
    # preenche o miolo da copa
    for _ in range(25):
        p = center + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.7, 0.9))) * 2.0
        centers.append((p, 1.1))
    normals = leaf_cards(lb, luv, centers, (1.1, 1.7), center, rnd)
    leaves = to_object("Leaves", lb)
    idx_normals = {v.index: n for v, n in zip(leaves.data.vertices, list(normals.values()))}
    finish_leaves(leaves, idx_normals)
    return [trunk_obj, leaves]


def build_pine(name, seed):
    rnd = random.Random(seed)
    h = rnd.uniform(9.0, 12.0)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    trunk = curve(Vector((0, 0, -0.3)), Vector((0, 0, 1)), h, 14, wobble=0.03, seed=seed)
    tr = [0.3 * (1 - k / 15) + 0.03 for k in range(len(trunk))]
    tr[0] *= 1.3
    add_branch(bm, uv, trunk, tr, 9)
    lb = bmesh.new()
    luv = lb.loops.layers.uv.new("UVMap")
    centers = []
    z = h * 0.25
    whorl = 0
    while z < h - 0.3:
        t = z / h
        L = (1 - t) * 3.2 + 0.4
        count = rnd.randint(5, 7)
        for b in range(count):
            a = b / count * math.pi * 2 + whorl * 0.7 + rnd.uniform(-0.2, 0.2)
            d = Vector((math.cos(a), math.sin(a), rnd.uniform(-0.05, 0.2)))
            base = Vector((0, 0, z - 0.3))
            br = curve(base, d, L, 4, gravity=0.07, wobble=0.08, seed=seed + whorl * 10 + b)
            add_branch(bm, uv, br, [0.06 * (1 - t) * (1 - i / 5) + 0.012 for i in range(len(br))], 5)
            # cartões de agulhas ao longo do galho
            for i in range(len(br) - 1):
                ax = br[i + 1] - br[i]
                centers.append((br[i], ax.length * 1.9, ax.normalized()))
                centers.append((br[i] + ax * 0.5, ax.length * 1.5, ax.normalized()))
        z += rnd.uniform(0.45, 0.65)
        whorl += 1
    # pontinha
    top = trunk[-1]
    for k in range(3):
        a = k * 2.1
        c = top - Vector((0, 0, 0.6))
        centers.append((c, 1.0, Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 1)).normalized()))
    normals = leaf_cards(lb, luv, centers, (0.9, 1.1), Vector((0, 0, h * 0.55)), rnd)
    trunk_obj = to_object("Trunk", bm)
    leaves = to_object("Leaves", lb)
    idx_normals = {v.index: n for v, n in zip(leaves.data.vertices, list(normals.values()))}
    finish_leaves(leaves, idx_normals)
    return [trunk_obj, leaves]


def build_bush(name, seed):
    rnd = random.Random(seed)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    ends = []
    for b in range(5):
        a = b * 1.3
        br = curve(Vector((0, 0, -0.1)), Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 1)), 1.0, 3, wobble=0.3, seed=seed + b)
        add_branch(bm, uv, br, [0.04, 0.03, 0.02, 0.01], 5)
        ends += br[1:]
    trunk_obj = to_object("Trunk", bm)
    lb = bmesh.new()
    luv = lb.loops.layers.uv.new("UVMap")
    center = Vector((0, 0, 0.6))
    centers = [(p, 0.7) for p in ends] + [(center + Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), rnd.uniform(-0.3, 0.3))), 0.7) for _ in range(10)]
    normals = leaf_cards(lb, luv, centers, (0.8, 1.1), center, rnd)
    leaves = to_object("Leaves", lb)
    idx_normals = {v.index: n for v, n in zip(leaves.data.vertices, list(normals.values()))}
    finish_leaves(leaves, idx_normals)
    return [trunk_obj, leaves]


def build_rock(name, seed):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=1.0)
    off = Vector((seed * 3.1, seed * 1.7, seed * 0.3))
    rnd = random.Random(seed)
    sx, sy, sz = rnd.uniform(0.9, 1.4), rnd.uniform(0.8, 1.2), rnd.uniform(0.55, 0.85)
    for v in bm.verts:
        p = v.co.copy()
        d = noise.fractal(p * 1.2 + off, 0.5, 2.0, 5) * 0.35
        d += noise.ridged_multi_fractal(p * 2.0 + off, 0.8, 2.0, 3, 1.0, 2.0) * 0.06
        v.co = p * (1.0 + d)
        v.co.x *= sx
        v.co.y *= sy
        v.co.z *= sz
        # facetas: achata em alguns planos (cara de pedra lascada)
        for k in range(3):
            n = Vector((math.cos(seed + k * 2.1), math.sin(seed + k * 2.1), 0.3 * (k - 1))).normalized()
            lim = 0.75 + 0.1 * k
            dist = v.co.dot(n)
            if dist > lim:
                v.co -= n * (dist - lim) * 0.85
        if v.co.z < -0.25:
            v.co.z = -0.25 + (v.co.z + 0.25) * 0.2
    for f in bm.faces:
        f.smooth = True
    obj = to_object("Rock", bm)
    return [obj]


def export(name, objs):
    os.makedirs(OUT, exist_ok=True)
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_materials="NONE", export_yup=True, export_normals=True)
    print("exportado", path)


def main():
    builders = [("oak_1", build_oak, 1), ("oak_2", build_oak, 2), ("oak_3", build_oak, 3),
                ("pine_1", build_pine, 4), ("pine_2", build_pine, 5), ("pine_3", build_pine, 6),
                ("bush_1", build_bush, 7), ("bush_2", build_bush, 8),
                ("rock_1", build_rock, 1), ("rock_2", build_rock, 2), ("rock_3", build_rock, 3), ("rock_4", build_rock, 4)]
    for name, fn, seed in builders:
        reset()
        objs = fn(name, seed)
        export(name, objs)


if __name__ == "__main__":
    main()
