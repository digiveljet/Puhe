"""Renders the landing page's fn key: Blender -b --factory-startup -P scripts/make-key.py -- out.png [pixels] [samples]"""
import math
import sys

import bpy

out, *rest = sys.argv[sys.argv.index("--") + 1:]
pixels = int(rest[0]) if rest else 1200
samples = int(rest[1]) if len(rest) > 1 else 300

for block in list(bpy.data.objects):
    bpy.data.objects.remove(block)
scene = bpy.context.scene

# One closed shape, built from rounded-square rings: (half width, corner radius, height).
HEIGHT, BASE, TOP = 0.56, 1.0, 0.77
POINTS, STRAIGHT = 40, 56  # per corner, and per straight side


def ring(half, radius, z):
    radius = min(radius, half)
    points = []
    for corner, (sx, sy) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)]):
        for step in range(POINTS):
            angle = (corner + step / (POINTS - 1)) * math.pi / 2
            points.append((sx * (half - radius) + radius * math.cos(angle), sy * (half - radius) + radius * math.sin(angle), z))
        # Without points along the straight side the surface would shade in long triangles.
        x, y, _ = points[-1]
        dx, dy = [(-1, 0), (0, -1), (1, 0), (0, 1)][corner]
        for step in range(1, STRAIGHT + 1):
            along = 2 * (half - radius) * step / (STRAIGHT + 1)
            points.append((x + dx * along, y + dy * along, z))
    return points


def smooth(t):
    return t * t * (3 - 2 * t)


EDGE = 0.075  # rounding between the sides and the top
DISH = 0.075  # depth of the hollow
rings = [ring(BASE - 0.035, 0.30, 0.0), ring(BASE - 0.010, 0.31, 0.012), ring(BASE, 0.32, 0.04)]
for i in range(1, 40):  # sides, slightly curved in
    t = i / 40
    half = BASE + (TOP + EDGE * 0.55 - BASE) * (t ** 0.86)
    rings.append(ring(half, 0.32 - 0.05 * t, 0.04 + (HEIGHT - EDGE - 0.04) * t))
start = TOP + EDGE * 0.55
for i in range(1, 17):  # rounded edge
    a = i / 16 * math.pi / 2
    rings.append(ring(start - EDGE * (1 - math.cos(a)), 0.27 - 0.03 * i / 16, HEIGHT - EDGE + EDGE * math.sin(a)))
inner = start - EDGE
for i in range(1, 70):  # the hollow
    t = i / 70
    half = inner * (1 - t)
    # Depth follows the position, not the ring, or the corners would leave creases.
    rings.append([(x, y, HEIGHT - DISH * smooth((1 - (x / inner) ** 2) * (1 - (y / inner) ** 2)))
                  for x, y, _ in ring(half, 0.24 * (1 - t) + half * smooth(t) * 0.75, 0)])

count = 4 * (POINTS + STRAIGHT)
verts = [p for r in rings for p in r] + [(0, 0, HEIGHT - DISH)]
faces = [(i * count + j, i * count + (j + 1) % count, (i + 1) * count + (j + 1) % count, (i + 1) * count + j)
         for i in range(len(rings) - 1) for j in range(count)]
last = (len(rings) - 1) * count
faces += [(last + j, last + (j + 1) % count, len(verts) - 1) for j in range(count)]
faces.append(tuple(reversed(range(count))))
mesh = bpy.data.meshes.new("Key")
mesh.from_pydata(verts, [], faces)
mesh.validate()
mesh.shade_smooth()
key = bpy.data.objects.new("Key", mesh)
scene.collection.objects.link(key)

# Matte black plastic with the finest grain.
plastic = bpy.data.materials.new("Plastic")
plastic.use_nodes = True
nodes, links = plastic.node_tree.nodes, plastic.node_tree.links
shader = nodes["Principled BSDF"]
shader.inputs["Base Color"].default_value = (0.0105, 0.0098, 0.0112, 1)
shader.inputs["Roughness"].default_value = 0.37
shader.inputs["Specular IOR Level"].default_value = 0.55
noise, bump = nodes.new("ShaderNodeTexNoise"), nodes.new("ShaderNodeBump")
noise.inputs["Scale"].default_value = 620
bump.inputs["Strength"].default_value = 0.018
bump.inputs["Distance"].default_value = 0.01
links.new(noise.outputs["Fac"], bump.inputs["Height"])
links.new(bump.outputs["Normal"], shader.inputs["Normal"])
mesh.materials.append(plastic)


def area(name, place, target, size, power, colour):
    lamp = bpy.data.lights.new(name, "AREA")
    lamp.shape, lamp.size, lamp.size_y = "RECTANGLE", *size
    lamp.energy, lamp.color = power, colour
    lamp_object = bpy.data.objects.new(name, lamp)
    lamp_object.location = place
    direction = [t - p for t, p in zip(target, place)]
    from mathutils import Vector
    lamp_object.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(lamp_object)


area("Softbox", (-0.5, 3.4, 4.2), (0, 0.1, 0.4), (3.8, 1.3), 105, (1.0, 0.94, 0.90))
area("Left", (-3.6, -0.4, 1.1), (0, 0, 0.25), (1.8, 3.4), 210, (1.0, 0.27, 0.36))
area("Right", (3.6, 0.3, 1.3), (0, 0, 0.25), (1.8, 3.4), 230, (1.0, 0.50, 0.30))
area("Front", (0.0, -4.0, 0.7), (0, 0, 0.2), (3.6, 1.5), 210, (1.0, 0.32, 0.40))
world = scene.world or bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (1.0, 0.33, 0.26, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.10

# From above and slightly in front, so the base frames the top on all four sides.
camera_data = bpy.data.cameras.new("Camera")
camera_data.lens = 120
camera = bpy.data.objects.new("Camera", camera_data)
tilt, distance = math.radians(12), 8.9
camera.location = (0, -math.sin(tilt) * distance, math.cos(tilt) * distance)
camera.rotation_euler = (tilt, 0, 0)
scene.collection.objects.link(camera)
scene.camera = camera

scene.render.engine = "CYCLES"
scene.cycles.samples = samples
scene.cycles.use_denoising = True
try:
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "METAL"
    prefs.get_devices()
    for device in prefs.devices:
        device.use = True
    scene.cycles.device = "GPU"
except Exception as error:  # the CPU gives the same picture, only slower
    print("Rendering on the CPU:", error)
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = pixels
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
