"""Generate the original IRON FRONT asset kits with Blender 4.3.2.

Run: blender -b --factory-startup --python-exit-code 1 --python <this file>
"""
import csv
import math
from pathlib import Path

import bpy


SOURCE = Path(__file__).resolve().parent
REPO = SOURCE.parents[2]
FACTIONS = {
    "meridian": (
        (0.045, 0.105, 0.145), (0.20, 0.38, 0.47), (0.025, 0.80, 0.68),
        (0.45, 0.65, 0.72), (0.030, 0.19, 0.24),
    ),
    "forge": (
        (0.16, 0.052, 0.036), (0.43, 0.15, 0.085), (1.0, 0.43, 0.075),
        (0.55, 0.35, 0.25), (0.20, 0.067, 0.028),
    ),
    "frontier": (
        (0.09, 0.075, 0.058), (0.26, 0.22, 0.16), (0.48, 0.75, 0.13),
        (0.55, 0.43, 0.31), (0.18, 0.24, 0.072),
    ),
}
INFANTRY = ("rifle_squad", "rocket_infantry", "engineer")
VEHICLES = {
    "meridian": ("harvester", "scout_rover", "lance_tank", "pulse_artillery"),
    "forge": ("harvester", "bulwark_tank", "crusher_carrier", "siege_crawler"),
}
VEHICLE_SIZES = {
    "harvester": (1.52, 2.12), "scout_rover": (0.88, 1.50),
    "lance_tank": (1.42, 2.05), "pulse_artillery": (1.65, 2.15),
    "bulwark_tank": (1.80, 2.30), "crusher_carrier": (1.65, 2.18),
    "siege_crawler": (2.10, 2.62),
}
BUILDING_SIZES = {
    "command_center": (3.65, 3.00, 1.65), "generator": (2.30, 2.40, 0.85),
    "refinery": (3.40, 2.80, 1.30), "barracks": (2.55, 2.42, 1.08),
    "vehicle_factory": (3.65, 3.80, 1.45), "guard_turret": (1.75, 1.75, 0.55),
    "radar_station": (2.32, 2.40, 1.22), "tech_laboratory": (3.00, 2.65, 1.50),
    "repair_depot": (3.20, 2.85, 0.55),
}
PROPS = ("basin_tile", "relay_tile", "flux_deposit", "industrial_barrier", "relay_wreck")
EFFECTS = ("selection_indicator", "muzzle_flash", "impact", "smoke", "explosion")


def palette(faction):
    finish = {}
    for name, color, metallic, roughness in zip(
        ("Armor", "Panel", "Signal", "Edge", "Glazing"),
        FACTIONS[faction],
        (0.25, 0.40, 0.15, 0.55, 0.02),
        (0.51, 0.38, 0.47, 0.43, 0.31),
    ):
        material = bpy.data.materials.new(f"{faction.title()} {name}")
        material.use_nodes = True
        material.diffuse_color = (*color, 1.0)
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = (*color, 1.0)
        shader.inputs["Metallic"].default_value = metallic
        shader.inputs["Roughness"].default_value = roughness
        if name == "Signal":
            shader.inputs["Emission Color"].default_value = (*color, 1.0)
            shader.inputs["Emission Strength"].default_value = 0.25
        finish[name.lower()] = material
    return finish


class Model:
    def __init__(self, name, faction, materials):
        self.name = name
        self.forge = faction == "forge"
        self.finish = materials
        self.parts = {}
        self.root = self.pivot(name)
        self.body = self.pivot("Body", self.root)

    def pivot(self, name, parent=None, position=(0, 0, 0)):
        label = f"{self.name}_{name}" if parent else name
        pivot = bpy.data.objects.new(label, None)
        bpy.context.collection.objects.link(pivot)
        pivot.parent = parent
        pivot.location = position
        return pivot

    def mesh(self, name, parent, points, faces, material, bevel=0.0):
        geometry = bpy.data.meshes.new(name)
        geometry.from_pydata(points, [], faces)
        geometry.update()
        part = bpy.data.objects.new(name, geometry)
        bpy.context.collection.objects.link(part)
        part.parent = parent
        part.data.materials.append(self.finish[material])
        if bevel:
            bpy.context.view_layer.objects.active = part
            modifier = part.modifiers.new("Machined edges", "BEVEL")
            modifier.width = bevel
            modifier.segments = 1
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        self.parts.setdefault(parent, []).append(part)
        return part

    def prism(self, name, parent, outline, bottom, top, material, bevel=0.0):
        count = len(outline)
        points = [(x, y, z) for z in (bottom, top) for x, y in outline]
        faces = [tuple(reversed(range(count))), tuple(range(count, count * 2))]
        faces += [(i, (i + 1) % count, (i + 1) % count + count, i + count) for i in range(count)]
        return self.mesh(name, parent, points, faces, material, bevel)

    def box(self, name, parent, at, size, material="panel", bevel=0.015):
        x, y, z = at
        w, d, h = [n / 2.0 for n in size]
        outline = [(x-w, y-d), (x+w, y-d), (x+w, y+d), (x-w, y+d)]
        return self.prism(name, parent, outline, z-h, z+h, material, bevel)

    def plate(self, name, parent, at, size, material="panel", taper=0.28):
        x, y, z = at
        w, d, h = [n / 2.0 for n in size]
        cut = min(w, d) * taper
        outline = [
            (x-w+cut, y-d), (x+w-cut, y-d), (x+w, y-d+cut),
            (x+w, y+d-cut), (x+w-cut, y+d), (x-w+cut, y+d),
            (x-w, y+d-cut), (x-w, y-d+cut),
        ]
        return self.prism(name, parent, outline, z-h, z+h, material, min(cut*0.4, h*0.35, 0.035))

    def cylinder(self, name, parent, at, radius, depth, material="edge", sides=8, axis="z"):
        x, y, z = at
        half = depth / 2.0
        ring = [(radius*math.cos(i*math.tau/sides), radius*math.sin(i*math.tau/sides)) for i in range(sides)]
        indices = list(range(sides))
        faces = [tuple(reversed(indices)), tuple(i+sides for i in indices)]
        faces += [(i,(i+1)%sides,(i+1)%sides+sides,i+sides) for i in indices]
        if axis == "x":
            points = [(x+h,y+a,z+b) for h in (-half,half) for a,b in ring]
        elif axis == "y":
            points = [(x+b,y+h,z+a) for h in (-half,half) for a,b in ring]
        else:
            points = [(x+a,y+b,z+h) for h in (-half,half) for a,b in ring]
        return self.mesh(name,parent,points,faces,material)

    def shard(self, parent, at, radius, height, material, skew=(0.0, 0.0)):
        x, y, z = at
        sx, sy = skew
        outline = [(x+radius*math.cos(i*math.tau/6),y+radius*math.sin(i*math.tau/6)) for i in range(6)]
        points = [(a,b,z) for a,b in outline]
        points += [(x+(a-x)*0.7,y+(b-y)*0.7,z+height*0.67) for a,b in outline]
        points.append((x+sx,y+sy,z+height))
        faces = [(5,4,3,2,1,0)]
        faces += [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)]
        faces += [(i+6,(i+1)%6+6,12) for i in range(6)]
        return self.mesh("Faceted crystal",parent,points,faces,material)

    def consolidate(self):
        for pivot, pieces in self.parts.items():
            bpy.ops.object.select_all(action="DESELECT")
            for piece in pieces:
                piece.select_set(True)
            bpy.context.view_layer.objects.active = pieces[0]
            if len(pieces) > 1:
                bpy.ops.object.join()
            mesh = bpy.context.object
            mesh.name = f"{pivot.name}Mesh"
            mesh.data.name = f"{pivot.name}Geometry"


def animate(pivot, name, channels):
    """Create an independent named NLA clip from local transform keys."""
    bpy.context.scene.frame_set(0)
    data = pivot.animation_data_create()
    track_states = [track.mute for track in data.nla_tracks]
    for track in data.nla_tracks:
        track.mute = True
    data.action = None
    originals = {channel: getattr(pivot, channel).copy() for channel in channels}
    for channel, keys in channels.items():
        for frame, value in keys:
            setattr(pivot, channel, value)
            pivot.keyframe_insert(data_path=channel, frame=frame)
    action = data.action
    action.name = name
    for curve in action.fcurves:
        for point in curve.keyframe_points:
            point.interpolation = "LINEAR"
    track = data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, action)
    strip.extrapolation = "NOTHING"
    data.action = None
    for channel, value in originals.items():
        setattr(pivot, channel, value)
    for old_track, muted in zip(data.nla_tracks, track_states):
        old_track.mute = muted


def infantry(model, unit):
    b = model.body
    for side in (-1, 1):
        x = side*0.14
        leg = model.pivot("LeftLeg" if side < 0 else "RightLeg",b,(x,0,0.58))
        model.box("Boot",leg,(0,0.045,-0.485),(0.23,0.38,0.19),"armor")
        model.box("Greave",leg,(0,0,-0.29),(0.20,0.27,0.30))
        model.box("Knee plate",leg,(0,0.12,-0.16),(0.17,0.08,0.16),"edge")
        animate(leg,"move",{"rotation_euler":[(1,(0.44*side,0,0)),(12,(-0.44*side,0,0)),
                                              (24,(0.44*side,0,0))]})
        model.box("Arm",b,(side*0.30,0.025,0.70),(0.16,0.23,0.30),"armor")
        model.plate("Shoulder",b,(side*0.27,-0.015,0.91),(0.22,0.30,0.19),"panel",
                    0.22 if model.forge else 0.88)
        model.box("Shoulder stripe",b,(side*0.27,-0.018,1.01),(0.12,0.23,0.035),"signal")
    model.plate("Chest",b,(0,0,0.76),(0.46,0.34,0.44),"panel",0.28 if model.forge else 0.90)
    if model.forge:
        model.box("Rebreather pack",b,(0,-0.22,0.79),(0.35,0.15,0.33),"armor")
    else:
        model.plate("Spine shell",b,(0,-0.20,0.82),(0.27,0.18,0.32),"edge",0.90)
    model.plate("Helmet",b,(0,0.027,1.14),(0.27,0.27,0.23),"armor",0.22 if model.forge else 0.78)
    model.box("Visor",b,(0,0.154,1.167),(0.20,0.045,0.061),"signal",0.009)
    if unit == "rifle_squad":
        model.box("Rifle silhouette",b,(0.31,0.29,0.78),(0.13,0.53,0.16),"armor")
        model.box("Rifle barrel",b,(0.31,0.62,0.80),(0.075,0.20,0.075),"edge")
    elif unit == "rocket_infantry":
        model.cylinder("Shoulder launcher",b,(0.31,0.055,1.06),0.13,0.62,"armor",8,"y")
        model.cylinder("Launcher ring",b,(0.31,0.37,1.06),0.145,0.07,"edge",8,"y")
    else:
        model.plate("Utility backpack",b,(0,-0.24,0.83),(0.49,0.26,0.38),"edge",0.32)
        model.box("Service case",b,(0.33,0.19,0.59),(0.19,0.32,0.28),"signal")
        model.cylinder("Service antenna",b,(-0.19,-0.32,1.17),0.023,0.39,"edge")
    animate(b,"idle",{"location":[(1,(0,0,0)),(15,(0,0,0.025)),(30,(0,0,0))]})
    animate(b,"move",{
        "location":[(1,(0,0,0)),(6,(0,0,0.07)),(12,(0,0,0)),(18,(0,0,0.07)),(24,(0,0,0))],
        "rotation_euler":[(1,(0,0.08,0)),(12,(0,-0.08,0)),(24,(0,0.08,0))],
    })
    action = "work" if unit == "engineer" else "fire"
    animate(b,action,{"rotation_euler":[(1,(0,0,0)),(4,(-0.16,0,0)),(13,(0,0,0))]})
    animate(b,"death",{
        "rotation_euler":[(1,(0,0,0)),(18,(0,1.37,0))],
        "location":[(1,(0,0,0)),(18,(-0.28,0,0.20))],
    })


def vehicle(model, unit):
    b = model.body
    w, d = VEHICLE_SIZES[unit]
    tracked = unit != "scout_rover"
    for side in (-1, 1):
        x = side*w*0.5
        if tracked:
            model.plate("Track bogie",b,(x,0,0.24),(w*0.32,d,0.46),"armor",0.58)
            count = 5 if model.forge else 4
            for i in range(count):
                y = d*(i/(count-1)-0.5)*0.72
                model.cylinder("Wheel tread",b,(x+side*w*0.155,y,0.23),0.13,w*0.04,"edge",8,"x")
            model.plate("Track guard",b,(x,-d*0.06,0.52),(w*0.34,d*0.82,0.20),"panel",
                        0.30 if model.forge else 0.93)
        else:
            for y in (-d*0.34,d*0.34):
                corner = ("Left" if side < 0 else "Right") + ("Front" if y > 0 else "Rear")
                wheel = model.pivot(corner+"Wheel",b,(x,y,0.2))
                model.cylinder("Wheel",wheel,(0,0,0),0.20,0.17,"armor",10,"x")
                model.cylinder("Hubcap",wheel,(side*0.095,0,0),0.11,0.06,"edge",8,"x")
                model.box("Wheel rim marker",wheel,(side*0.11,0,0.09),(0.034,0.031,0.10),"panel")
                animate(wheel,"movement",{"rotation_euler":[(1,(0,0,0)),(5,(-math.pi*0.5,0,0)),
                    (9,(-math.pi,0,0)),(13,(-1.5*math.pi,0,0)),(16,(-math.tau,0,0))]})
        model.box("Identification rail",b,(x*0.87,d*0.18,0.66),(w*0.09,d*0.31,0.06),"signal")
    model.plate("Lower hull",b,(0,0,0.39),(w*0.97,d*0.88,0.36),"armor",0.40)
    shape = 0.25 if model.forge else 0.96
    model.plate("Armored hull",b,(0,-d*0.03,0.64),(w*0.91,d*0.80,0.36),"panel",shape)
    model.plate("Front viewport",b,(0,d*0.26,0.78),(w*0.56,d*0.25,0.11),"glazing",shape)
    model.box("Rear cooling grille",b,(0,-d*0.38,0.78),(w*0.65,d*0.16,0.14),"edge")
    for side in (-1,1):
        model.box("Headlamp",b,(w*0.30*side,d*0.42,0.54),(w*0.16,d*0.08,0.11),"signal")
    bearing = model.pivot("Bearing",b,(0,-d*0.10,0.87))
    mount = model.pivot("Turret" if unit != "harvester" else "Collector",bearing)
    if unit == "harvester":
        model.plate("Flux bin",mount,(0,-d*0.20,0.20),(w*0.78,d*0.48,0.40),"armor",shape)
        for x in (-0.28,0,0.28):
            model.shard(mount,(x,-d*0.2,0.29),0.10,0.32,"signal",(0.025,0))
        for side in (-1,1):
            model.box("Collector fork",mount,(w*0.32*side,d*0.47,-0.50),(w*0.17,d*0.45,0.16),"edge")
    elif unit in ("pulse_artillery","siege_crawler"):
        model.plate("Siege housing",mount,(0,-d*0.12,0.19),(w*0.77,d*0.56,0.36),"armor",shape)
        barrel_count = 2 if model.forge else 3
        for i in range(barrel_count):
            x = (i-(barrel_count-1)*0.5)*w*0.23
            model.cylinder("Long barrel",mount,(x,d*0.28,0.47),w*0.083,d*0.90,"edge",8,"y")
            model.cylinder("Muzzle collar",mount,(x,d*0.73,0.47),w*0.11,d*0.11,"signal",8,"y")
        for side in (-1,1):
            model.box("Stabilizer",b,(side*w*0.60,-d*0.29,0.22),(w*0.25,d*0.48,0.29),"panel")
    elif unit == "crusher_carrier":
        model.plate("Deployment cabin",mount,(0,-d*0.04,0.29),(w*0.74,d*0.66,0.57),"armor",shape)
        model.box("Front ram",b,(0,d*0.52,0.39),(w*1.10,d*0.18,0.34),"edge")
        model.cylinder("Hatch repeater",mount,(0,d*0.31,0.45),w*0.064,d*0.37,"edge",8,"y")
    else:
        model.plate("Turret shell",mount,(0,0,0.15),(w*0.61,d*0.41,0.30),"armor",shape)
        model.cylinder("Turret barrel",mount,(0,d*0.33,0.16),w*0.077,d*0.58,"edge",8,"y")
        model.cylinder("Muzzle collar",mount,(0,d*0.61,0.16),w*0.10,d*0.10,"signal",8,"y")
        if unit == "scout_rover":
            model.cylinder("Recon mast",mount,(w*0.30,-d*0.15,0.25),0.024,0.47,"edge")
            model.box("Recon pennant",mount,(w*0.37,-d*0.15,0.44),(0.15,0.056,0.08),"signal")
    animate(b,"movement",{"location":[(1,(0,0,0)),(8,(0,0,0.025)),(16,(0,0,0))]})
    animate(mount,"harvest" if unit=="harvester" else "turret_rotation",
            {"rotation_euler":[(1,(0,0,0)),(15,(0,0,0.32)),(31,(0,0,-0.30)),(45,(0,0,0))]})
    if unit!="harvester":
        animate(mount,"fire",{"location":[(1,(0,0,0)),(3,(0,-0.19,0)),(12,(0,0,0))]})
    animate(b,"destruction",{
        "rotation_euler":[(1,(0,0,0)),(20,(0.11,0.28,0.03))],
        "location":[(1,(0,0,0)),(20,(0,-0.13,-0.18))],
    })


def building(model, unit):
    b = model.body
    w,d,h = BUILDING_SIZES[unit]
    cut = 0.26 if model.forge else 0.93
    model.plate("Ground plinth",b,(0,0,0.10),(w,d,0.20),"armor",cut)
    model.plate("Foundation ledge",b,(0,0,0.23),(w*0.92,d*0.91,0.12),"edge",cut)
    model.plate("Structural core",b,(0,-d*0.04,h*0.5+0.22),(w*0.77,d*0.77,h),"panel",cut)
    model.plate("Roof frame",b,(0,-d*0.05,h+0.23),(w*0.83,d*0.79,0.18),"armor",cut)
    for side in (-1,1):
        x = side*w*0.40
        model.box("Corner brace",b,(x,-d*0.22,h*0.45+0.25),(w*0.12,d*0.15,h*0.90),"edge")
        model.box("Entrance marker",b,(side*w*0.28,d*0.41,h*0.41+0.27),(w*0.03,d*0.08,h*0.60),"signal")
        model.plate("Faction roof rail",b,(side*w*0.25,-d*0.03,h+0.37),(w*0.12,d*0.55,0.13),
                    "signal",cut)
        if model.forge:
            model.box("Backing ribs",b,(x,d*0.19,h*0.50+0.24),(w*0.11,d*0.20,h),"armor")
        else:
            model.plate("Tapered buttress",b,(x,d*0.10,h*0.30+0.23),(w*0.18,d*0.37,h*0.66),
                        "glazing",0.94)
    if model.forge:
        model.box("Heavy roof spine",b,(0,-d*0.29,h+0.43),(w*0.76,d*0.13,0.32),"edge")
    else:
        for side in (-1,1):
            x = side*w*0.38
            model.shard(b,(x,-d*0.33,h+0.30),w*0.082,h*0.35,"panel",(-x*0.24,d*0.04))
    model.box("Roll-up access door",b,(0,d*0.355,h*0.33+0.23),(w*0.39,d*0.12,h*0.62),"glazing")
    for rib in range(3):
        model.box("Door rib",b,(0,d*0.426,h*0.64+0.16-rib*0.13),(w*0.38,0.035,0.042),"edge",0.008)
    attachment = model.pivot("RoofEquipment",b,(0,-d*0.06,h+0.39))
    if unit == "command_center":
        model.plate("Command crown",attachment,(0,0,0.31),(w*0.46,d*0.39,0.58),"panel",cut)
        model.plate("Panoramic bridge",attachment,(0,d*0.056,0.59),(w*0.48,d*0.41,0.21),"glazing",cut)
        model.cylinder("Command antenna",attachment,(0,-d*0.08,0.85),0.046,0.50,"signal")
    elif unit == "generator":
        for x in (-w*0.19,w*0.19):
            model.cylinder("Power coil",attachment,(x,0,0.73),w*0.11,1.37,"armor",10)
            for z in (0.42,0.67,0.92,1.17):
                model.cylinder("Coil band",attachment,(x,0,z),w*0.14,0.095,"signal",10)
    elif unit == "refinery":
        for x in (-w*0.19,w*0.19):
            model.cylinder("Silo",attachment,(x,-d*0.09,0.39),w*0.14,0.74,"edge",12)
            model.cylinder("Flux tank band",attachment,(x,-d*0.09,0.54),w*0.15,0.13,"signal",12)
        model.box("Hopper belt",attachment,(0,d*0.18,-0.29),(w*0.26,d*0.63,0.16),"armor")
    elif unit == "barracks":
        for x in (-w*0.18,w*0.18):
            model.plate("Barracks canopy",attachment,(x,d*0.08,0.27),(w*0.32,d*0.50,0.46),
                        "panel",cut)
            model.box("Vent",attachment,(x,0,0.52),(w*0.18,d*0.24,0.06),"edge")
    elif unit == "vehicle_factory":
        for x in (-w*0.24,w*0.24):
            model.box("Factory beam",attachment,(x,0,0.36),(w*0.12,d*0.72,0.61),"edge")
        model.box("Bridge crane",attachment,(0,d*0.03,0.57),(w*0.60,d*0.11,0.16),"signal")
        model.box("Factory apron",b,(0,d*0.39,0.13),(w*0.56,d*0.38,0.13),"edge")
    elif unit == "guard_turret":
        model.cylinder("Turret seat",attachment,(0,0,0.22),w*0.26,0.43,"armor",10)
        model.plate("Turret shield",attachment,(0,0,0.49),(w*0.51,d*0.45,0.37),"panel",cut)
        model.cylinder("Turret emitter",attachment,(0,d*0.34,0.53),w*0.10,d*0.56,"edge",10,"y")
        model.cylinder("Emitter collar",attachment,(0,d*0.64,0.53),w*0.13,0.13,"signal",8,"y")
    elif unit == "radar_station":
        model.cylinder("Radar support",attachment,(0,0,0.34),w*0.12,0.67,"edge")
        model.plate("Radar array",attachment,(0,0,0.79),(w*0.70,d*0.19,0.47),"panel",cut)
        for side in (-1,1):
            model.box("Signal reflector",attachment,(side*w*0.19,d*0.10,0.79),
                      (w*0.15,d*0.06,0.28),"signal")
    elif unit == "tech_laboratory":
        model.plate("Laboratory ring",attachment,(0,0,0.17),(w*0.57,d*0.49,0.27),"glazing",cut)
        model.shard(attachment,(0,0,0.27),w*0.21,0.91,"signal",(0.08,0.0))
        for side in (-1,1):
            model.cylinder("Instrument tower",attachment,(w*0.25*side,-d*0.13,0.36),w*0.07,0.67,"edge")
    else:
        for side in (-1,1):
            x = w*0.32*side
            model.box("Hydraulic lift",attachment,(x,d*0.17,0.61),(w*0.11,d*0.21,1.15),"edge")
            model.box("Lift arm",attachment,(x*0.57,d*0.27,0.88),(w*0.28,d*0.20,0.15),"signal")
        model.box("Maintenance platform",b,(0,d*0.30,0.38),(w*0.57,d*0.52,0.20),"edge")
    animate(b,"construction",{"scale":[(1,(1,1,0.04)),(26,(1,1,0.72)),(37,(1,1,1))]})
    if unit in ("radar_station","guard_turret"):
        angles = [(1,(0,0,0)),(25,(0,0,math.pi*0.5)),(49,(0,0,math.pi)),
                  (73,(0,0,math.pi*1.5)),(97,(0,0,math.tau))] if unit=="radar_station" else [
                      (1,(0,0,0)),(18,(0,0,0.28)),(54,(0,0,-0.28)),(73,(0,0,0))]
        animate(attachment,"idle",{"rotation_euler":angles})
    else:
        animate(attachment,"idle",{"scale":[(1,(1,1,1)),(25,(1,1,1.024)),(49,(1,1,1))]})
    animate(b,"damage",{"rotation_euler":[(1,(0,0,0)),(4,(0.018,-0.025,0)),(12,(0,0,0))]})
    animate(b,"destruction",{
        "location":[(1,(0,0,0)),(31,(0,0,-0.39))],
        "rotation_euler":[(1,(0,0,0)),(31,(0.13,0.17,0.0))],
    })


def prop(model, asset):
    b = model.body
    if asset in ("basin_tile","relay_tile"):
        model.box("Terrain slab",b,(0,0,-0.12),(4,4,0.24),"panel",0)
        if asset == "basin_tile":
            for x,y,r,h in [(-1.43,-1.19,0.17,0.24),(1.1,1.62,0.19,0.22),(1.56,-1.52,0.12,0.13)]:
                model.shard(b,(x,y,0),r,h,"edge",(0.04,0.04))
        else:
            for side in (-1,1):
                model.box("Relay inset strip",b,(1.81*side,0,0.01),(0.13,3.88,0.04),"armor",0.006)
            for stagger in (-1.37,0,1.37):
                model.box("Segment seam",b,(stagger,0,0.012),(0.015,3.47,0.025),"edge",0)
    elif asset == "flux_deposit":
        model.plate("Flux basin",b,(0,0,0.12),(2.1,1.75,0.24),"armor",0.60)
        for i,(x,y,r,h) in enumerate(
            [(0,0,0.34,1.19),(-0.57,0.2,0.22,0.71),(0.5,-0.27,0.24,0.78),
             (0.22,0.47,0.20,0.54),(-0.31,-0.47,0.13,0.49)]
        ):
            model.shard(b,(x,y,0.20),r,h,"signal" if i%2==0 else "glazing",(x*0.25,y*0.24))
    elif asset == "industrial_barrier":
        for side in (-1,1):
            model.plate("Barrier foot",b,(side*0.82,0,0.125),(0.43,0.80,0.25),"armor")
            model.box("Barrier post",b,(side*0.82,0,0.55),(0.24,0.34,0.92),"edge")
        model.box("Barrier beam",b,(0,0,0.66),(1.71,0.25,0.26))
        for x in (-0.59,0,0.59):
            model.box("Marker inset",b,(x,0.15,0.66),(0.29,0.08,0.17),"signal")
    else:
        model.plate("Collapsed steel base",b,(0,0,0.16),(1.85,1.22,0.32),"armor",0.70)
        model.plate("Broken relay drum",b,(0.13,0.04,0.38),(0.92,0.87,0.48),"panel",0.68)
        for x,y,z,r,h in [(-0.49,0.03,0.27,0.21,0.50),(0.35,0.36,0.25,0.17,0.39)]:
            model.shard(b,(x,y,z),r,h,"edge",(0.32,-0.21))


def effect(model, asset):
    b = model.body
    if asset == "selection_indicator":
        radius, sides = 0.68, 24
        points = [(r*math.cos(i*math.tau/sides),r*math.sin(i*math.tau/sides),0.02)
                  for r in (radius*0.88,radius) for i in range(sides)]
        faces = [(i,i+sides,(i+1)%sides+sides,(i+1)%sides) for i in range(sides)]
        model.mesh("Ground ring",b,points,faces,"signal")
        return
    if asset == "muzzle_flash":
        for i in range(5):
            angle = math.tau*i/5
            model.shard(b,(0.09*math.cos(angle),0.09*math.sin(angle),0),0.067,0.48,
                        "signal",(0.22*math.cos(angle),0.22*math.sin(angle)))
        size = [(1,(0.1,0.1,0.1)),(3,(1,1,1)),(8,(0.01,0.01,0.01))]
    elif asset == "impact":
        for i in range(7):
            angle = math.tau*i/7
            model.shard(b,(0.07*math.cos(angle),0.07*math.sin(angle),0),0.043,0.47,
                        "edge",(0.50*math.cos(angle),0.50*math.sin(angle)))
        size = [(1,(0.1,0.1,0.1)),(4,(1,1,1)),(14,(0.01,0.01,0.01))]
    else:
        dark = asset == "smoke"
        for i in range(6):
            angle = math.tau*i/6
            model.plate("Burst cell",b,(0.4*math.cos(angle),0.4*math.sin(angle),0.25+i*0.09),
                        (0.56,0.54,0.50),"armor" if dark else ("signal" if i%2 else "edge"),0.84)
        size = [(1,(0.1,0.1,0.1)),(12,(1,1,1)),(32,(0.01,0.01,0.01))]
        if dark:
            animate(b,"drift",{
                "location":[(1,(0,0,0)),(32,(0.16,0.08,0.91))],
                "scale":size,
            })
            return
    animate(b,"burst",{"scale":size})


def export_model(model, path, index, collection):
    model.consolidate()
    bpy.ops.object.select_all(action="DESELECT")
    for node in [model.root,*model.root.children_recursive]:
        node.select_set(True)
    bpy.context.view_layer.objects.active = model.root
    path.parent.mkdir(parents=True,exist_ok=True)
    bpy.context.scene.frame_set(0)
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",export_apply=True,
                              use_selection=True,export_animation_mode="NLA_TRACKS",
                              export_anim_slide_to_zero=True,export_nla_strips=True)
    # Editable source fleet is arranged without altering the GLB's local origin.
    for node in model.root.children_recursive:
        if node.animation_data:
            for track in node.animation_data.nla_tracks:
                track.mute = True
    model.body.location = (0,0,0)
    model.body.rotation_euler = (0,0,0)
    model.body.scale = (1,1,1)
    model.root.location = ((index%5)*5.5, -(index//5)*5.5, 0)
    for node in [model.root,*model.root.children_recursive]:
        for old in tuple(node.users_collection):
            old.objects.unlink(node)
        collection.objects.link(node)


def generate():
    original_registry = REPO/"assets"/"manifest.csv"
    with original_registry.open(newline="",encoding="utf-8") as stream:
        provenance = csv.DictReader(stream)
        fields = provenance.fieldnames
        rows = [row for row in provenance if "faction_kits/" not in row["modifications"]]
    for faction in FACTIONS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.preferences.filepaths.save_version = 0
        scene = bpy.context.scene
        scene.unit_settings.system = "METRIC"
        scene.unit_settings.scale_length = 1.0
        scene.render.fps = 24
        scene.frame_start = 0
        materials = palette(faction)
        specs = [("units", key, infantry) for key in INFANTRY]
        if faction in VEHICLES:
            specs += [("units",key,vehicle) for key in VEHICLES[faction]]
            specs += [("buildings",key,building) for key in BUILDING_SIZES]
        else:
            specs = [("props",key,prop) for key in PROPS]+[("effects",key,effect) for key in EFFECTS]
        blend = SOURCE/f"{faction}_kit.blend"
        for index,(group,key,builder) in enumerate(specs):
            label = f"{faction}_{key}"
            collection = bpy.data.collections.new(label)
            scene.collection.children.link(collection)
            model = Model(label,faction,materials)
            builder(model,key)
            out = (
                REPO/"assets"/"effects"/f"{key}.glb" if group=="effects"
                else REPO/"assets"/"models"/faction/group/f"{key}.glb"
            )
            export_model(model,out,index,collection)
            rows.append({
                "path":str(out.relative_to(REPO)),
                "source_url":"",
                "creator":"CloudGPT project",
                "license":"Original project asset",
                "modifications":f"Generated with art_source/blender/faction_kits/build_kits.py; source {blend.relative_to(REPO)}",
                "attribution":f"IRON FRONT {label.replace('_',' ')}",
            })
        bpy.context.scene.frame_set(0)
        bpy.ops.wm.save_as_mainfile(filepath=str(blend))
    with original_registry.open("w",newline="",encoding="utf-8") as stream:
        writer = csv.DictWriter(stream,fieldnames=fields,lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


if __name__=="__main__":
    generate()
