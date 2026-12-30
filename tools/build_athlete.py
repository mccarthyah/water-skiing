"""Build the original Wake Riders athlete. Run with Blender --background --factory-startup -P tools/build_athlete.py."""
from math import cos, sin, pi
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
(ROOT / "assets").mkdir(exist_ok=True)
(ROOT / "build").mkdir(exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

# Authored in the simulation's frame, metres, Y up, nose towards -Z.
def xyz(p):
    x, y, z = p
    return x, -z, y


def rgb(hexcode):
    return tuple((int(hexcode[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4))


INK, SEAM, SUIT, DEEP, SLATE = "172435", "71879a", "3a556e", "293e56", "52708a"
SHELL, ICE, TEAL = "f5f7f6", "bce9ef", "13c5c2"
FIRE, RED, GOLD = "ff812e", "c73f22", "ffc248"
SKIN, SHADE = "dd9c76", "a46046"

# A deforming mesh with a shared vertex palette and different surface finishes.
points, faces, weights, shades, materials = [], [], [], [], []
def vertex(p, bone):
    points.append(xyz(p))
    weights.append(bone if isinstance(bone, dict) else {bone: 1})
    return len(points) - 1


def face(ids, color, mat):
    faces.append(ids)
    shades.append(rgb(color))
    materials.append(mat)


def loft(bone, rows, color, mat=0, n=20, warp=None):
    """Sections are (height, lateral radius, depth radius, optional centre Z and X)."""
    rings = []
    for j, row in enumerate(rows):
        y, w, d, z, x = (*row, 0, 0)[:5]
        ring = []
        for i in range(n):
            a = i * 2 * pi / n
            p = (x + w * cos(a), y, z + d * sin(a))
            if warp:
                p = warp(p, a, j)
            ring.append(vertex(p, bone(y) if callable(bone) else bone))
        if rings:
            prev = rings[-1]
            for i in range(n):
                c = color(i, j-1) if callable(color) else color
                face([prev[i-1], ring[i-1], ring[i], prev[i]], c, mat)
        rings.append(ring)
    face(rings[0], color(0, 0) if callable(color) else color, mat)
    face(rings[-1][::-1], color(0, len(rows)-2) if callable(color) else color, mat)


def oval(bone, at, radii, color, mat=0, n=12):
    x, y, z = at
    w, h, d = radii
    sections = [(y + h*sin(a), w*cos(a), d*cos(a), z, x)
                for a in (-1.51, -1.08, -.57, 0, .57, 1.08, 1.51)]
    loft(bone, sections, color, mat, n)


def cord(bone, path, r, color, mat=0, n=7):
    line = list(map(Vector, path))
    prev = []
    for j, p in enumerate(line):
        t = (line[min(j+1, len(line)-1)] - line[max(0, j-1)]).normalized()
        if not prev:
            v = t.orthogonal().normalized()
        w = t.cross(v).normalized()
        v = w.cross(t).normalized()
        ring = [vertex(p + r*(v*cos(i*2*pi/n) + w*sin(i*2*pi/n)), bone) for i in range(n)]
        if prev:
            for i in range(n):
                face([prev[i-1], prev[i], ring[i], ring[i-1]], color, mat)
        else:
            face(ring[::-1], color, mat)
        prev = ring
    face(prev, color, mat)


def panel(bone, corners, color, mat=0):
    face([vertex(p, bone) for p in corners], color, mat)


def blend(a, b, amount):
    t = min(1, max(0, amount))
    return {a: 1-t, b: t}


# Rest pivot, length, parent. Rest axes are read back from the GLB in Godot.
bones = {"pelvis": ((0, 0, 0), .16, None),
         "torso": ((0, 0, 0), .54, "pelvis"),
         "head": ((0, .735, 0), .155, "torso")}
for side, suffix in [(-1, "_l"), (1, "_r")]:
    x, arm = side * .1, side * .211
    thigh, shin, foot = [k+suffix for k in ("thigh", "shin", "foot")]
    upper, fore, hand = [k+suffix for k in ("upper", "fore", "hand")]
    bones.update({thigh: ((x, 0, 0), -.42, "pelvis"), shin: ((x, -.42, 0), -.42, thigh),
                  foot: ((x, -.84, 0), -.07, shin), upper: ((arm, .5, 0), -.31, "torso"),
                  fore: ((arm, .19, 0), -.31, upper), hand: ((arm, -.12, 0), -.075, fore)})

    def leg(y):
        if y > -.1:
            return blend(thigh, "pelvis", (y+.10)/.17)
        return blend(shin, thigh, (y+.485)/.13)

    def leg_colors(i, j):
        if j in (5, 6, 7, 8, 9) and i >= 11:
            return INK
        if j in (3, 12) and (i <= 3 or i >= 18 if side > 0 else 8 <= i <= 13):
            return TEAL
        if 3 <= i <= 8:
            return DEEP
        return SLATE if j < 6 else SUIT

    rows = [(-.865,.041,.047),(-.75,.041,.047),(-.68,.049,.057,.009),
            (-.62,.061,.068,.013),(-.60,.064,.07,.013),(-.535,.066,.072,.011),
            (-.485,.058,.061),(-.451,.062,.065,-.003),(-.42,.068,.068,-.005),
            (-.387,.067,.071),(-.347,.065,.074),(-.29,.074,.084,-.003),
            (-.21,.088,.096),(-.196,.089,.097),(-.127,.094,.106,.007),
            (-.063,.097,.116,.015),(.012,.094,.118,.017),(.057,.072,.088,.008)]
    loft(leg, [(*r[:3], r[3] if len(r)>3 else 0, x) for r in rows], leg_colors)

    def sleeve(y):
        if y > .42:
            return blend(upper, "torso", (y-.42)/.24)
        return blend(fore, upper, (y-.131)/.118)

    def sleeve_colors(i, j):
        if j == 1:
            return ICE
        if j == 9:
            return TEAL
        if j in (10, 11):
            return FIRE
        if 2 <= j <= 5 and 1 <= i <= 9:
            return SLATE
        return DEEP if j <= 2 or j > 11 else SUIT

    rows = [(-.137,.03),(-.084,.033),(-.071,.035),(-.038,.037),(.064,.051),
            (.117,.055),(.156,.048),(.19,.048),(.229,.048),(.298,.059),
            (.344,.062),(.355,.062),(.394,.065),(.417,.069),(.467,.078),
            (.508,.076),(.542,.061),(.565,.038),(.573,.015)]
    loft(sleeve, [(y, r, r*1.09, 0, arm) for y, r in rows], sleeve_colors)

    # Glove knuckles, thumb, fingers curled around the bar.
    oval(hand, (arm,-.12,0), (.047,.043,.043), INK)
    oval(hand, (arm,-.148,.013), (.038,.019,.032), SLATE)
    for k in range(4):
        u = arm + (k-1.5)*.019
        cord(hand, [(u,-.14,.023),(u,-.143,-.025),(u,-.112,-.039),(u,-.094,-.028)], .010, INK)
    oval(hand, (arm-side*.038,-.11,.014), (.017,.023,.035), DEEP)
    # High-top wake bindings, shaped sole, gussets and crossed lacing.
    def binding(y):
        return blend(foot, shin, (y+.819)/.102)

    loft(binding, [(-.899,.069,.144,-.043,x),(-.877,.071,.146,-.043,x),
                (-.842,.068,.144,-.042,x),(-.824,.067,.129,-.037,x),
                (-.8,.064,.094,-.012,x),(-.765,.063,.073,0,x),(-.727,.062,.067,0,x)],
         lambda i,j: [SLATE,INK,DEEP,SUIT,INK,SEAM][j], 1)
    for h in (-.747,-.778):
        loft(binding, [(h,.067,.078,0,x),(h+.018,.067,.077,0,x)], FIRE if h>-.76 else INK, n=14)
    for k in range(3):
        z = -.145 + k*.025
        cord(foot, [(x-.042,-.822+.009*k,z),(x,-.809+.009*k,z+.013),
                    (x+.042,-.822+.009*k,z)], .004, ICE, n=5)

# Continuous neoprene waist under the vest. The pelvis can rotate independently.
loft(lambda y: blend("pelvis", "torso", (y+.04)/.23),
     [(-.096,.104,.087,.02),(-.054,.166,.126,.024),(.014,.174,.142,.021),
      (.088,.154,.123),(.18,.142,.112),(.32,.165,.123),(.447,.196,.129),
      (.502,.212,.108),(.554,.118,.086),(.566,.08,.067)], DEEP, n=28)
loft(lambda y: blend("torso","head",(y-.55)/.15),
     [(.53,.1,.079),(.577,.075,.066),(.649,.061,.063),(.716,.074,.069)], SKIN)
loft("torso", [(.512,.105,.086),(.565,.087,.078),(.592,.077,.072)], INK)
# Segmented flotation foam. Sculpted shoulder openings and contrasting side panels.
def vest_color(i, j):
    if i in (0,1,2,15,16,17,18,31):
        return INK
    if i in (3,14,19,30):
        return RED
    if i in (5,12,21,28) and j >= 6:
        return GOLD
    return FIRE

def sculpt(p,a,j):
    x,y,z = p
    return x,y-.072*abs(cos(a))**4*max(0,(y-.39)/.14),z

loft("torso", [(.078,.16,.136),(.092,.172,.145),(.163,.172,.141),(.2,.169,.139),
               (.265,.178,.146),(.32,.192,.154),(.405,.208,.165),(.464,.209,.156),
               (.501,.199,.134),(.534,.166,.111),(.553,.108,.09)], vest_color, 0, 32, sculpt)
for y,w,d in [(.099,.178,.153),(.213,.183,.151)]:
    loft("torso", [(y,w,d),(y+.034,w+.003,d+.003)], INK, n=32)
    for z in (-d,d):
        cord("torso",[(-.04,y+.017,z),(0,y+.017,z*1.04),(.04,y+.017,z)],.016,SLATE,1,8)
    for s in (-1,1):
        cord("torso", [(s*.08,y+.012,d*.914),(s*.108,y+.012,d*.81)],.006,GOLD)
for s in (-1,1):
    cord("torso", [(s*.145,.289,.105),(s*.17,.404,.108),(s*.165,.484,.087),
                   (s*.142,.531,.04),(s*.14,.536,-.031),(s*.153,.475,-.101),
                   (s*.14,.373,-.122)],.019,INK)
    cord("torso", [(s*.17,.41,.11),(s*.166,.453,.101)],.02,ICE,1)
    cord("torso", [(s*.125,.294,.112),(s*.099,.27,.128),(0,.269,.151)],.006,RED)
cord("torso", [(0,.099,-.151),(0,.28,-.15),(0,.404,-.168),(0,.478,-.155),(0,.53,-.119)],.009,INK)
# Panel graphic follows the curvature of the back.
def back(x, y):
    z = .168 - (.24*max(0, y-.405) + .105*max(0, .405-y))
    return (x,y,(z*(1-(x/.208)**2)**.5)+.005)

def patch(x0,x1,y0,y1,c):
    panel("torso", [back(x0,y0),back(x1,y0),back(x1,y1),back(x0,y1)],c)

# Two alpine peaks between the shoulder straps.
for offset, size in [(-.035,.072),(.038,.056)]:
    for side in [-1,1]:
        stripe = [back(offset,.426),back(offset+size*side,.346),
                  back(offset+(size-.023)*side,.346),back(offset,.397)]
        panel("torso", stripe if side < 0 else stripe[::-1],SHELL,1)
patch(-.056,.056,.317,.329,INK)

# Sculpted face, chin strap, ear protection and tinted wraparound lens.
loft("head", [(-.12,.035,.041,-.049),(-.105,.055,.063,-.038),(-.072,.073,.091,-.019),
              (-.035,.08,.105,-.004),(.006,.083,.11),(.055,.085,.106),(.104,.073,.082)],
     SKIN, n=24)
oval("head",(0,-.029,-.11),(.016,.027,.016),SKIN)
cord("head",[(-.024,-.066,-.108),(0,-.069,-.112),(.024,-.066,-.108)],.003,SHADE)
oval("head",(0,.01,-.068),(.097,.04,.061),INK,1)
oval("head",(0,.008,-.078),(.093,.033,.056),"127f99",2,20)
for s in (-1,1):
    oval("head",(s*.089,-.016,.004),(.021,.05,.049),INK,1)
    oval("head",(s*.104,-.016,.004),(.009,.034,.031),SLATE,1)
    cord("head",[(s*.094,-.017,.008),(s*.059,-.103,-.029),(s*.024,-.121,-.055)],.009,INK)
    cord("head",[(s*.088,.011,-.084),(s*.098,.004,.003),(s*.077,-.029,.075)],.012,INK)
# Pearl shell with a dipped rear and a raised front brim.
def shell(p,a,j):
    x,y,z = p
    return (x, y - (.054*sin(a) + .019)*(1-j/9), z+.014)

def helmet_paint(i,j):
    if j == 0 or (j in (5,6) and i in (5,12,21,28)):
        return INK
    return FIRE if j==1 or i in (7,10,23,26) else SHELL

loft("head", [(.017,.104,.128),(.026,.109,.133),(.035,.111,.135),(.052,.111,.136),
              (.084,.104,.132),(.114,.092,.117),(.134,.071,.092),
              (.145,.049,.065),(.151,.025,.033),(.153,.006,.009)],
     helmet_paint,1,32,shell)
for s in (-1,1):
    cord("head",[(s*.085,.012,.087),(s*.054,.02,.125),(0,.019,.146)],.011,INK)
oval("head",(0,.064,-.11),(.105,.009,.045),INK,1,18)

# Convert the authored local face and helmet coordinates to bind space.
points = [(x,y,z+.735) if w == {"head":1} else (x,y,z)
          for (x,y,z),w in zip(points,weights)]

mesh = bpy.data.meshes.new("Summit")
mesh.from_pydata(points, [], faces)
obj = bpy.data.objects.new("Summit", mesh)
bpy.context.collection.objects.link(obj)
for name, roughness, metallic in [("Neoprene",.69,0), ("Shell",.32,.12), ("Lens",.12,.52)]:
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    paint = tree.nodes.new("ShaderNodeVertexColor")
    paint.layer_name = "Paint"
    shader = tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    tree.links.new(paint.outputs["Color"], shader.inputs["Base Color"])
    mesh.materials.append(material)
colors = mesh.color_attributes.new(name="Paint", type="BYTE_COLOR", domain="CORNER")
for polygon, color, index in zip(mesh.polygons, shades, materials):
    polygon.use_smooth = len(polygon.vertices) <= 4
    polygon.material_index = index
    for corner in polygon.loop_indices:
        colors.data[corner].color = (*color,1)

armature = bpy.data.armatures.new("Athlete")
rig = bpy.data.objects.new("Athlete", armature)
bpy.context.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for name, (head, length, parent) in bones.items():
    bone = armature.edit_bones.new(name)
    bone.head = xyz(head)
    bone.tail = xyz((head[0], head[1]+length, head[2]))
    if parent:
        bone.parent = armature.edit_bones[parent]
bpy.ops.object.mode_set(mode='OBJECT')
groups = {name: obj.vertex_groups.new(name=name) for name in bones}
for i, influence in enumerate(weights):
    for name, amount in influence.items():
        if amount > 0:
            groups[name].add([i], amount, 'REPLACE')
obj.parent = rig
obj.modifiers.new("Skin", 'ARMATURE').object = rig
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "build" / "athlete.blend"))
bpy.ops.export_scene.gltf(filepath=str(ROOT / "assets" / "athlete.glb"), export_format="GLB",
                          export_animations=False, export_yup=True, export_skins=True)
print("Exported", len(points), "vertices,", len(bones), "bones")

