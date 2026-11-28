"""Build the original Meridian relay used to verify the Blender → Godot pipeline."""

import math
from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parents[3]
SOURCE = Path(__file__).resolve().parent
ASSET = ROOT / "assets" / "pipeline" / "meridian_relay.glb"


def material(name, color, metallic, roughness):
    finish = bpy.data.materials.new(name)
    finish.diffuse_color = (*color, 1.0)
    finish.use_nodes = True
    shader = finish.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return finish


def assign_mesh(name, finish, bevel):
    mesh = bpy.context.object
    mesh.name = name
    mesh.data.materials.append(finish)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        modifier = mesh.modifiers.new("Machined edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
        mesh.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    return mesh


def cylinder(name, radius, depth, location, finish, bevel=0.025):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=8, radius=radius, depth=depth, location=location
    )
    return assign_mesh(name, finish, bevel)


def box(name, location, dimensions, finish, bevel=0.025):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    bpy.context.object.dimensions = dimensions
    return assign_mesh(name, finish, bevel)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    scene.render.fps = 24
    scene.frame_start = 1
    scene.frame_end = 121

    dark = material("Ceramic graphite", (0.047, 0.084, 0.122), 0.36, 0.53)
    steel = material("Brushed blue steel", (0.28, 0.42, 0.50), 0.40, 0.32)
    teal = material("Meridian cyan", (0.018, 0.76, 0.69), 0.05, 0.33)
    amber = material("Signal amber", (1.0, 0.42, 0.11), 0.12, 0.36)

    root = bpy.data.objects.new("RelayRoot", None)
    scene.collection.objects.link(root)
    cylinders = [
        cylinder("Foundation", 1.38, 0.26, (0, 0, 0.13), dark),
        cylinder("Deck rim", 1.20, 0.12, (0, 0, 0.31), steel),
        cylinder("Mast", 0.37, 1.28, (0, 0, 1.0), dark),
        cylinder("Status band", 0.39, 0.12, (0, 0, 0.81), teal),
        cylinder("Rotor bearing", 0.32, 0.15, (0, 0, 1.65), steel),
    ]
    for part in cylinders:
        part.parent = root
    for direction in (-1, 1):
        pod = box("Deck housing", (direction * 0.72, 0, 0.55), (0.36, 0.57, 0.39), steel)
        pod.parent = root
        strip = box("Housing indicator", (direction * 0.72, 0, 0.76), (0.22, 0.24, 0.045), amber)
        strip.parent = root

    rotor = bpy.data.objects.new("ScannerRotor", None)
    scene.collection.objects.link(rotor)
    rotor.parent = root
    rotor.location.z = 1.77
    mast_cap = cylinder("Rotating cap", 0.27, 0.16, (0, 0, 0.06), teal)
    mast_cap.parent = rotor
    dish = box("Scanner body", (0, 0, 0.28), (1.78, 0.31, 0.32), steel)
    dish.parent = rotor
    scanner = box("Scanner aperture", (0, -0.177, 0.28), (1.52, 0.065, 0.18), teal)
    scanner.parent = rotor
    for direction in (-1, 1):
        tip = box("Scanner tip", (direction * 0.92, 0, 0.28), (0.12, 0.40, 0.22), dark)
        tip.parent = rotor

    for quarter in range(5):
        rotor.rotation_euler.z = quarter * math.tau / 4
        rotor.keyframe_insert(data_path="rotation_euler", frame=1 + quarter * 30)
    action = rotor.animation_data.action
    action.name = "Scan-loop"
    for curve in action.fcurves:
        for point in curve.keyframe_points:
            point.interpolation = "LINEAR"

    scene.frame_set(1)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE / "meridian_relay.blend"))
    bpy.ops.export_scene.gltf(filepath=str(ASSET), export_format="GLB", export_apply=True)


if __name__ == "__main__":
    build()
