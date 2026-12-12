"""Renderiza prévias do mago (Cycles na CPU). Uso: python tools/blender/preview.py [pasta_saida]"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import build_wizard as bw  # noqa: E402

out_dir = sys.argv[1] if len(sys.argv) > 1 else "/tmp/wizard_preview"
os.makedirs(out_dir, exist_ok=True)
arm = bw.build_all()
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.render.resolution_x = 640
scene.render.resolution_y = 800
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.62, 0.75, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
scene.world = world
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.5
sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.lens = 50
scene.collection.objects.link(cam)
scene.camera = cam


def look(cam, pos, target):
    cam.location = pos
    d = Vector(target) - Vector(pos)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def shot(name, pos, target, action=None, frame=0):
    for t in arm.animation_data.nla_tracks:
        t.mute = True
    if action:
        arm.animation_data.action = bpy.data.actions[action]
        scene.frame_set(frame)
    else:
        if arm.animation_data:
            arm.animation_data.action = None
        scene.frame_set(0)
        bw.clear_pose(arm)
    look(cam, pos, target)
    scene.render.filepath = os.path.join(out_dir, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("render", scene.render.filepath)


views = sys.argv[2].split(",") if len(sys.argv) > 2 else ["front", "side", "face", "walk", "cast"]
if "front" in views:
    shot("front", (0.4, -4.2, 1.3), (0, 0, 1.1))
if "side" in views:
    shot("side", (-4.0, -0.5, 1.3), (0, 0, 1.1))
if "face" in views:
    shot("face", (0.25, -1.1, 1.68), (0, 0, 1.64))
if "walk" in views:
    shot("walk", (-3.0, -3.0, 1.3), (0, 0, 1.0), "Walk", 8)
if "cast" in views:
    shot("cast", (-3.0, -3.0, 1.4), (0, 0, 1.1), "Cast", 9)
if "run" in views:
    shot("run", (-4.0, -0.5, 1.3), (0, 0, 1.0), "Run", 5)
