"""Render both rosters from the same faction models the match uses.

Run from the project root with blender -b -t 2 -P art_source/blender/portraits/render_portraits.py.
"""

from pathlib import Path
import math

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[3]


def look_at(obj, target):
    obj.rotation_euler = (target - obj.location).to_track_quat("-Z", "Y").to_euler()


def render(source, output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    scene = bpy.context.scene
    corners = [
        obj.matrix_world @ Vector(point)
        for obj in scene.objects if obj.type == "MESH"
        for point in obj.bound_box
    ]
    low = Vector([min(v[i] for v in corners) for i in range(3)])
    high = Vector([max(v[i] for v in corners) for i in range(3)])
    center = (low + high) * 0.5
    scale = max(high - low)
    bpy.ops.object.camera_add(location=center + Vector((6, -8, 5)) * scale)
    scene.camera = bpy.context.object
    scene.camera.data.type = "ORTHO"
    scene.camera.data.ortho_scale = scale * 1.45
    look_at(scene.camera, center)

    scene.world = bpy.data.worlds.new("Portrait backdrop")
    scene.world.color = (0.15, 0.15, 0.15)
    for offset, power, color in [
        ((3, -5, 6), 650, (0.75, 0.89, 1.0)),
        ((-4, 1, 5), 420, (0.91, 0.98, 1.0)),
        ((2, 3, 3), 500, (1.0, 0.77, 0.52)),
    ]:
        bpy.ops.object.light_add(type="AREA", location=center + Vector(offset) * scale)
        light = bpy.context.object
        light.data.energy = power * math.pow(scale, 2)
        light.data.size = 3.0 * scale
        light.data.color = color
        look_at(light, center)

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = False
    scene.render.film_transparent = True
    scene.render.resolution_x = 128
    scene.render.resolution_y = 128
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    output.parent.mkdir(parents=True, exist_ok=True)
    scene.render.filepath = str(output)
    bpy.ops.render.render(write_still=True)


for faction in ("meridian", "forge"):
    for source in sorted((ROOT / "assets" / "models" / faction / "units").glob("*.glb")):
        render(source, ROOT / "assets" / "portraits" / faction / (source.stem + ".png"))
