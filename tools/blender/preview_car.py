# Szybki podgląd modelu: python tools/blender/preview_car.py assets/cars/toro_verde.glb out.png [widok]
# widok: front34 (domyślnie), rear34, side, chase (kamera z gry, zza auta)
import math
import sys

import bpy
from mathutils import Vector

src, out = sys.argv[1], sys.argv[2]
view = sys.argv[3] if len(sys.argv) > 3 else "front34"

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = False
scene.render.resolution_x = 960
scene.render.resolution_y = 540
scene.view_settings.view_transform = "AgX"
scene.view_settings.exposure = -0.8

world = bpy.data.worlds.new("W")
scene.world = world
world.use_nodes = True
nt = world.node_tree
sky = nt.nodes.new("ShaderNodeTexSky")
nt.links.new(sky.outputs[0], nt.nodes["Background"].inputs[0])
nt.nodes["Background"].inputs[1].default_value = 0.35

bpy.ops.mesh.primitive_plane_add(size=60)
ground = bpy.context.active_object
mat = bpy.data.materials.new("Asphalt")
mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.05, 0.05, 0.055, 1)
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
ground.data.materials.append(mat)

bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), math.radians(10), math.radians(30)))
bpy.context.active_object.data.energy = 3.0

# Przód auta = +Y w Blenderze
positions = {
    "front34": (Vector((4.2, 5.2, 1.6)), Vector((0, 0.3, 0.5))),
    "rear34": (Vector((-4.0, -5.4, 1.7)), Vector((0, -0.3, 0.5))),
    "side": (Vector((7.5, 0, 0.9)), Vector((0, 0, 0.55))),
    "chase": (Vector((0, -5.0, 2.1)), Vector((0, 20.0, 1.0))),
    "frontlow": (Vector((1.2, 4.5, 1.1)), Vector((0.6, 1.2, 0.6))),
}
loc, target = positions[view]
bpy.ops.object.camera_add(location=loc)
cam = bpy.context.active_object
cam.data.lens = 40 if view != "chase" else 24
direction = target - loc
cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
scene.camera = cam
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
