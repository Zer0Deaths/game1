"""Build ASCENSION's gear: every tower's parts, FBX exports, manifest, .blend
files and preview renders.

Run with Blender 5.3 (or the bpy 5.3 module) from the game1 folder:

    blender --background --factory-startup --python-exit-code 1 \
        --python sandbox/ascension_gear/blender/build.py -- [towers...] [--no-render] [--fast]

Writes, under sandbox/ascension_gear/:
    exports/<tower>/<tower>_<part>.fbx  one MeshPart each, in studs, Roblox axes
    exports/manifest.json               parts (size, centre, role, tris) and kits
    src/GearManifest.luau               the same for the game
    blend/<tower>.blend                 every part laid out, painted per rarity
    renders/*.jpg                       preview sheets
"""

import importlib
import json
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path[:0] = [str(HERE / "lib"), str(HERE / "towers"), str(ROOT.parent.parent / "blender" / "lib")]

import bpy  # noqa: E402  (bpy first: the bpy module needs it before bmesh)
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import palette  # noqa: E402
import toon  # noqa: E402
from roblox_export import FBX_SETTINGS  # noqa: E402  (SHIFT's checked export settings)

STUD = 0.28
EXPORTS = ROOT / "exports"
BLENDS = ROOT / "blend"
RENDERS = ROOT / "renders"
# Roblox (x, y, z) -> Blender (-x, z, y): Roblox front (-Z) becomes Blender front (-Y).
AXES = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
# Toon restyle (v2, 16 Dec): every weapon is widened and thickened about its
# grip axis so it reads as chunky next to Astra's cartoon UI. (x, y, z) in the
# item frame; y (length) never changes. Armour is fitted to the body: untouched.
CHUNK = {"sword": (1.45, 1.0, 1.6), "shield": (1.0, 1.0, 1.7),
         "mage_staff": (1.4, 1.0, 1.4), "healer_staff": (1.4, 1.0, 1.4)}
# Staff heads grow as a whole (uniformly) about the top of the shaft instead.
HEAD_SCALE, HEAD_PIVOT = 1.45, (0.0, 3.0, 0.0)
# Doubled in v2: the outline hull copies every non-glow triangle. Still well under
# the vault's 20k cap per item.
BUDGET = {"sword": 6000, "shield": 9000, "mage_staff": 6000, "healer_staff": 6000, "armour": 18000}

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
RENDER = "--no-render" not in args
FAST = "--fast" in args
TOWERS = [a for a in args if not a.startswith("--")] or list(palette.TOWERS)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    u = bpy.context.scene.unit_settings
    u.system = "METRIC"
    u.scale_length = 1.0


def bounds(bm):
    lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
    hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
    return lo, hi


def prepare(part):
    """Clean, triangulate and measure a part (studs, Roblox axes)."""
    bm = part.bm
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lo, hi = bounds(bm)
    outline = toon.bake(bm, part.role, max(hi - lo))  # shading, UVs, outline hull (lib/toon.py)
    lo, hi = bounds(bm)
    return {
        "outline_tris": outline,
        "name": part.name,
        "role": part.role,
        "tris": len(bm.faces),
        "size": [round(hi[i] - lo[i], 4) for i in range(3)],
        "centre": [round((hi[i] + lo[i]) / 2, 4) for i in range(3)],
    }


def to_mesh(part, scale):
    me = bpy.data.meshes.new(part.name)
    bm = part.bm.copy()
    bmesh.ops.transform(bm, matrix=Matrix.Scale(scale, 4) @ AXES, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(38))
    me.materials.append(None)  # one slot; each instance fills it at object level
    return me


LUAU_GEO = ROOT / "roblox" / "src" / "geometry"


def _fmt(x):
    x = round(x, 3)
    return "0" if x == 0 else f"{x:g}"


def export_luau_geometry(part, tower_key, piece):
    """The part as a Luau module in Astra's geometry format (centre, v = x,y,z,
    normal index; n = normals; f = triangle corners), plus v2 fields: c = one
    shade byte per vertex (0-255, multiplies Part.Color), uv = u,v per vertex,
    and o = outline width. The outline hull itself is NOT in the module (it
    would double its size): the forge rebuilds it from v and f exactly as
    lib/toon.py does. centre already includes the hull, so the MeshPart's
    size and centre match the manifest. Studs, Roblox axes."""
    bm = part.bm.copy()
    hull = bm.faces.layers.int.get("hull")
    wl = bm.faces.layers.float.get("hull_width")
    width = 0.0
    if hull is not None:
        width = max(f[wl] for f in bm.faces) if len(bm.faces) else 0.0
        lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
        hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[hull]], context="FACES_ONLY")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    else:
        lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
        hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
    me = bpy.data.meshes.new("geo")
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(38))
    me.calc_loop_triangles()
    col = me.color_attributes["Col"].data
    uvl = me.uv_layers["UVMap"].data
    cn = me.corner_normals
    co = [v.co.copy() for v in me.vertices]
    centre = (lo + hi) / 2
    normals, verts, corners = {}, {}, []
    vlist, clist, uvlist = [], [], []
    for tri in me.loop_triangles:
        for li in tri.loops:
            vi = me.loops[li].vertex_index
            n = cn[li].vector
            nk = ",".join(_fmt(x) for x in n.normalized())
            ni = normals.setdefault(nk, len(normals) + 1)
            shade = int(round(max(0.0, min(1.0, col[li].color_srgb[0])) * 255))
            u, v = uvl[li].uv
            key = (vi, ni, shade, round(u, 3), round(v, 3))
            idx = verts.get(key)
            if idx is None:
                idx = verts[key] = len(verts) + 1
                p = co[vi] - centre
                vlist.append(f"{_fmt(p.x)},{_fmt(p.y)},{_fmt(p.z)},{ni}")
                clist.append(str(shade))
                uvlist.append(f"{_fmt(u)},{_fmt(1 - v)}")
            corners.append(str(idx))
    bpy.data.meshes.remove(me)
    out = LUAU_GEO / tower_key / f"{piece}.luau"
    out.parent.mkdir(parents=True, exist_ok=True)
    text = ("-- WRITTEN BY sandbox/ascension_gear/blender/build.py (v2 toon): don't edit by hand.\n"
            "-- Astra's geometry format plus c (shade byte per vertex) and uv. Studs, Roblox axes.\n"
            "return {\n centre=Vector3.new(" + ",".join(_fmt(x) for x in centre) + "),\n"
            " v={" + ",".join(vlist) + "},\n n={" + ",".join(normals) + "},\n"
            " f={" + ",".join(corners) + "},\n c={" + ",".join(clist) + "},\n uv={" + ",".join(uvlist) + "},\n"
            " o=" + _fmt(width) + "\n}\n")
    out.write_text(text)
    return len(text)


def export_fbx(part, folder):
    """One FBX per part, vertices in studs, SHIFT's export settings."""
    folder.mkdir(parents=True, exist_ok=True)
    me = to_mesh(part, 1.0)
    obj = bpy.data.objects.new(part.name, me)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = folder / f"{part.name}.fbx"
    bpy.ops.export_scene.fbx(filepath=str(path), **FBX_SETTINGS)
    bpy.data.objects.remove(obj)
    bpy.data.meshes.remove(me)
    return path


_mats = {}


def material(tower, rarity, role):
    key = (tower, rarity, role)
    if key in _mats:
        return _mats[key]
    rb_mat, colour, rough, metal, glow = palette.paint(tower, rarity, role)
    m = bpy.data.materials.new(f"{tower}_{rarity}_{role}")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    lin = [(c / 255) / 12.92 if c / 255 <= 0.04045 else (((c / 255) + 0.055) / 1.055) ** 2.4 for c in colour]
    bsdf.inputs["Base Color"].default_value = (*lin, 1)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if rb_mat == "Glass":
        bsdf.inputs["Transmission Weight"].default_value = 0.4
        bsdf.inputs["Coat Weight"].default_value = 0.6
    if rb_mat in ("Plastic", "Marble"):
        bsdf.inputs["Coat Weight"].default_value = 0.5
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*lin, 1)
        bsdf.inputs["Emission Strength"].default_value = glow
    m["roblox_material"] = rb_mat
    _mats[key] = m
    return m


# -- build -------------------------------------------------------------------

def build_tower(key):
    for mod in list(sys.modules):
        if mod in palette.TOWERS:
            del sys.modules[mod]
    tower = importlib.import_module(key).T
    kind_of, heads = {}, set()
    for kind, kit in tower.kits.items():
        for slot, options in kit["slots"].items():
            for plist in options.values():
                for p in plist:
                    kind_of.setdefault(p, kind)
                    if slot == "head" and kind.endswith("_staff"):
                        heads.add(p)
    # Each staff head option grows about its own lowest point, so it stays seated on the shaft.
    for kind, kit in tower.kits.items():
        if not kind.endswith("_staff"):
            continue
        for plist in kit["slots"].get("head", {}).values():
            low = min(v.co.y for p in plist for v in tower.parts[p].bm.verts)
            for p in plist:
                bm = tower.parts[p].bm
                bmesh.ops.scale(bm, vec=(HEAD_SCALE,) * 3, verts=bm.verts,
                                space=Matrix.Translation((0.0, -min(low, HEAD_PIVOT[1]), 0.0)))
                # A head that floated above the shaft (the shakujo did) is seated on it.
                drop = low - (HEAD_PIVOT[1] - 0.05)
                if drop > 0:
                    bmesh.ops.translate(bm, vec=(0.0, -drop, 0.0), verts=bm.verts)
    for name, part in tower.parts.items():
        if name in heads:
            continue
        k = CHUNK.get(kind_of.get(name))
        if k:
            bmesh.ops.scale(part.bm, vec=k, verts=part.bm.verts)
    info = {}
    for name, part in tower.parts.items():
        info[name] = prepare(part)
        export_fbx(part, EXPORTS / key)
        chars = export_luau_geometry(part, key, name)
        if chars > 190_000:
            print(f"[gear] WARNING {key}/{name}: geometry module is {chars} chars")
    kits = {}
    for kind, kit in tower.kits.items():
        variants = tower.variants(kind)
        worst = max(sum(info[p]["tris"] for p in plist) for _, plist in variants)
        if kind in BUDGET and worst > BUDGET[kind]:
            print(f"[gear] WARNING {key}/{kind}: {worst} tris, over its {BUDGET[kind]} budget")
        kits[kind] = {
            "frame": kit["frame"],
            "slots": kit["slots"],
            "flair": [list(r) for r in kit["flair"]] if kit["flair"] is not None else None,
            "variants": {vid: plist for vid, plist in variants},
            "max_tris": worst,
        }
        print(f"[gear] {key}/{kind}: {len(variants)} variants, up to {worst} tris")
    # Blender-side meshes (metres) for the .blend and the renders.
    meshes = {name: to_mesh(part, STUD) for name, part in tower.parts.items()}
    return tower, info, kits, meshes


def place_item(meshes, tower_key, plist, rarity, at, kit, coll, flair=True):
    """Instance an item's parts at a Blender matrix, painted for `rarity`."""
    objs = []
    for p in plist:
        role = meshes[p]["role"]
        ob = bpy.data.objects.new(f"{tower_key}_{p}_{rarity}", meshes[p]["mesh"])
        ob.matrix_world = at
        coll.objects.link(ob)
        ob.material_slots[0].link = "OBJECT"
        ob.material_slots[0].material = material(tower_key, rarity, role)
        objs.append(ob)
    if flair and kit["flair"] is not None and rarity in ("legendary", "mythic"):
        fl = Matrix(kit["flair"])
        for p in (["flair_ring"] if rarity == "legendary" else ["flair_ring", "flair_orbit"]):
            ob = bpy.data.objects.new(f"{tower_key}_{p}_{rarity}", meshes[p]["mesh"])
            # flair matrix is in studs, Roblox axes: convert to Blender metres.
            conv = AXES @ fl @ AXES.inverted()
            conv.translation = conv.translation * STUD
            ob.matrix_world = at @ conv
            coll.objects.link(ob)
            ob.material_slots[0].link = "OBJECT"
            ob.material_slots[0].material = material(tower_key, rarity, "glow")
            objs.append(ob)
    return objs


def world_bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def label(text, at, size, colour, coll):
    cu = bpy.data.curves.new(text, "FONT")
    cu.body = text
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "TOP"
    ob = bpy.data.objects.new(f"label_{text}", cu)
    ob.location = at
    ob.rotation_euler = (math.radians(90), 0, 0)
    m = bpy.data.materials.new(f"label_{text}")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    lin = [(c / 255) ** 2.2 for c in colour]
    bsdf.inputs["Base Color"].default_value = (*lin, 1)
    bsdf.inputs["Emission Color"].default_value = (*lin, 1)
    bsdf.inputs["Emission Strength"].default_value = 1.5
    cu.materials.append(m)
    coll.objects.link(ob)
    return ob


def layout_rows(rows, coll, gap=0.35, row_gap=0.55, turn=22):
    """rows: [[(meshes, tower, plist, rarity, kit, caption, caption_colour)]].
    Items are lined up left to right, rows top to bottom (Blender metres)."""
    placed_rows = []
    for row in rows:
        items = []
        for meshes, tkey, plist, rarity, kit, caption, ccol in row:
            rot = Matrix.Rotation(math.radians(turn), 4, "Z")
            objs = place_item(meshes, tkey, plist, rarity, rot, kit, coll)
            lo, hi = world_bounds(objs)
            items.append((objs, lo, hi, caption, ccol))
        placed_rows.append(items)
    y_cursor = 0.0
    all_objs = []
    for items in placed_rows:
        width = sum(hi.x - lo.x for _, lo, hi, _, _ in items) + gap * (len(items) - 1)
        height = max(hi.z - lo.z for _, lo, hi, _, _ in items)
        x = -width / 2
        base = y_cursor - height
        for objs, lo, hi, caption, ccol in items:
            dx = x - lo.x
            dz = base - lo.z
            for o in objs:
                o.matrix_world = Matrix.Translation((dx, 0, dz)) @ o.matrix_world
            if caption:
                lines = caption.replace("-", "\n").split("\n")
                size = 0.13 if len(lines) == 1 else 0.1
                all_objs.append(label("\n".join(lines), (x + (hi.x - lo.x) / 2, -0.6, base - 0.22), size, ccol, coll))
            all_objs += objs
            x += (hi.x - lo.x) + gap
        y_cursor = base - row_gap - 0.35
    return all_objs


def stage(objs, path, res=(1920, 1080), samples=64, pad=0.08):
    scene = bpy.context.scene
    lo, hi = world_bounds(objs)
    centre = (lo + hi) / 2
    w, h = hi.x - lo.x, hi.z - lo.z
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    aspect = res[0] / res[1]
    cam.data.ortho_scale = max(w, h * aspect) * (1 + pad)
    tilt = math.radians(6)
    cam.location = (centre.x, centre.y - 30 * math.cos(tilt), centre.z + 30 * math.sin(tilt))
    cam.rotation_euler = (math.pi / 2 - tilt, 0, 0)
    cam.data.clip_end = 100
    scene.camera = cam
    size = max(w, h)
    lights = []
    for name, loc, energy, sz, col in (
            ("key", (-0.6, -1.0, 0.9), 520, 0.7, (1.0, 0.95, 0.88)),
            ("fill", (0.9, -0.8, 0.1), 300, 0.9, (0.8, 0.88, 1.0)),
            ("rim", (0.2, 1.0, 0.7), 600, 0.6, (1.0, 0.9, 0.8))):
        lt = bpy.data.lights.new(name, "AREA")
        lt.energy = energy * (size / 4) ** 2
        lt.size = size * sz
        lt.color = col
        ob = bpy.data.objects.new(name, lt)
        ob.location = centre + Vector(loc) * size * 1.2
        d = centre - ob.location
        ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(ob)
        lights.append(ob)
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    nt = world.node_tree
    bg = nt.nodes["Background"]
    grad = nt.nodes.new("ShaderNodeTexGradient")
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapn = nt.nodes.new("ShaderNodeMapping")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    mapn.inputs["Rotation"].default_value = (0, math.radians(-90), 0)
    nt.links.new(coord.outputs["Generated"], mapn.inputs["Vector"])
    nt.links.new(mapn.outputs["Vector"], grad.inputs["Vector"])
    nt.links.new(grad.outputs["Fac"], ramp.inputs["Fac"])
    ramp.color_ramp.elements[0].color = (0.010, 0.009, 0.012, 1)
    ramp.color_ramp.elements[1].color = (0.12, 0.10, 0.08, 1)
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    bg.inputs["Strength"].default_value = 1.0
    scene.world = world
    r = scene.render
    r.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16 if FAST else samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    r.resolution_x, r.resolution_y = (res[0] // 2, res[1] // 2) if FAST else res
    r.film_transparent = False
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    r.image_settings.file_format = "JPEG"
    r.image_settings.quality = 90
    r.filepath = str(path)
    RENDERS.mkdir(exist_ok=True)
    bpy.ops.render.render(write_still=True)
    print(f"[render] {path}")
    for ob in lights + [cam]:
        bpy.data.objects.remove(ob)


def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)


def new_coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


RC = palette.RARITY_COLOUR


def main():
    manifest = {"studs_per_metre": round(1 / STUD, 6), "rarities": list(palette.RARITIES),
                "affinity": palette.AFFINITY, "affinity_bonus": palette.AFFINITY_BONUS, "towers": {}}
    reset()
    everything = {}
    mpath = EXPORTS / "manifest.json"
    if mpath.exists():
        manifest["towers"] = json.loads(mpath.read_text()).get("towers", {})
    for key in TOWERS:
        tower, info, kits, raw = build_tower(key)
        manifest["towers"][key] = {"title": tower.title, "parts": info, "kits": kits}
        meshes = {n: {"mesh": raw[n], "role": info[n]["role"]} for n in raw}
        everything[key] = (meshes, kits)
        # Sheet 1: rarity ladder (first variant of each kit in all five rarities).
        clear_scene()
        coll = new_coll(f"{key}_ladder")
        ladder = []
        first = {k: next(iter(kits[k]["variants"].values())) for k in kits}
        ladder.append([(meshes, key, first[k], r, kits[k], r.upper() if k == "sword" else "", RC[r])
                       for r in palette.RARITIES for k in ("sword", "shield")])
        ladder.append([(meshes, key, first[k], r, kits[k], "", RC[r])
                       for r in palette.RARITIES for k in ("mage_staff", "healer_staff")])
        objs = layout_rows(ladder, coll, gap=0.3)
        if RENDER:
            stage(objs, RENDERS / f"{key}_1_rarity_ladder.jpg")
        clear_scene()
        coll = new_coll(f"{key}_variants")
        allv = []
        for kind in ("sword", "shield"):
            allv.append([(meshes, key, plist, "epic", kits[kind], vid, (210, 205, 195))
                         for vid, plist in kits[kind]["variants"].items()])
        allv.append([(meshes, key, plist, "epic", kits[kind], f"{kind.split('_')[0]}-{vid}", (210, 205, 195))
                     for kind in ("mage_staff", "healer_staff") for vid, plist in kits[kind]["variants"].items()])
        wrapped = [row[i:i + 12] for row in allv for i in range(0, len(row), 12)]
        objs = layout_rows(wrapped, coll, gap=0.3)
        if RENDER:
            stage(objs, RENDERS / f"{key}_2_variants.jpg", res=(1920, 1920) if len(wrapped) > 4 else (1920, 1080))
        clear_scene()
        coll = new_coll(f"{key}_armour")
        mann = mannequin()
        arm = kits["armour"]
        row = []
        for r in palette.RARITIES:
            row.append((meshes, key, next(iter(arm["variants"].values())) + ["__mannequin__"], r, arm, r.upper(), RC[r]))
        meshes["__mannequin__"] = {"mesh": mann, "role": "cloth"}
        objs = layout_rows([row], coll, gap=0.45, turn=18)
        for o in objs:
            if "__mannequin__" in o.name:
                o.material_slots[0].material = mannequin_material()
        if RENDER:
            stage(objs, RENDERS / f"{key}_3_armour.jpg")
        # Save the .blend with everything laid out once more, all rarities.
        clear_scene()
        coll = new_coll(f"{key}_all_rarities")
        rows = []
        for kind in ("sword", "shield", "mage_staff", "healer_staff"):
            rows.append([(meshes, key, plist, r, kits[kind], f"{vid} {r}", RC[r]) for r in palette.RARITIES
                         for vid, plist in list(kits[kind]["variants"].items())[:2]])
        rows.append(row)
        layout_rows(rows, coll, gap=0.3)
        BLENDS.mkdir(exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=str(BLENDS / f"{key}.blend"), compress=True)
        print(f"[gear] saved {BLENDS / f'{key}.blend'}")
    if RENDER and all(t in everything for t in palette.TOWERS):
        hero(everything)
    EXPORTS.mkdir(exist_ok=True)
    mpath.write_text(json.dumps(manifest, indent=1))
    write_luau(manifest)


def rb(m):
    """A Roblox-frame CFrame (studs) as a Blender-frame matrix (metres)."""
    conv = AXES @ m @ AXES.inverted()
    conv.translation = conv.translation * STUD
    return conv


# Line-ups: (tower, role, rarity, [(kit, variant, where it is held)]).
HEROES = (
    ("egypt", "Healer", "legendary", [("healer_staff", "sistrum", "staff")]),
    ("norse", "Warrior", "mythic", [("sword", "bearded-knot-hammer", "sword")]),
    ("greek", "Shield", "legendary", [("shield", "pelte-laurel", "shield"), ("sword", "makhaira-flared-disc", "sword")]),
    ("japan", "Mage", "mythic", [("mage_staff", "gunbai", "staff")]),
)
ROLE_LINEUPS = {
    "warrior": [("egypt", [("sword", "scorpion-wings-scarab", "sword")]),
                ("norse", [("sword", "great-knot-hammer", "sword")]),
                ("greek", [("sword", "hero-flared-disc", "sword")]),
                ("japan", [("sword", "nodachi-round-tassel", "sword")])],
    "shield": [("egypt", [("shield", "sun-eye", "shield"), ("sword", "obelisk-crescent-lotus", "sword")]),
               ("norse", [("shield", "kite-straps", "shield"), ("sword", "bearded-bar-nut", "sword")]),
               ("greek", [("shield", "tower-trident", "shield"), ("sword", "xiphos-discs-ring", "sword")]),
               ("japan", [("shield", "maru-tomoe", "shield"), ("sword", "chokuto-mokko-kashira", "sword")])],
    "mage": [("egypt", [("mage_staff", "scarab", "staff")]), ("norse", [("mage_staff", "frost", "staff")]),
             ("greek", [("mage_staff", "helios", "staff")]), ("japan", [("mage_staff", "kitsune", "staff")])],
    "healer": [("egypt", [("healer_staff", "isis", "staff")]), ("norse", [("healer_staff", "apple", "staff")]),
               ("greek", [("healer_staff", "chalice", "staff")]), ("japan", [("healer_staff", "suzu", "staff")])],
}


def hold(where):
    from gear import cf, deg
    if where == "sword":  # right hand, blade up and a little forward
        return cf(1.5, 1.95, -0.55, rx=deg(-18), rz=deg(-8))
    if where == "staff":  # right hand, foot on the floor
        return cf(1.62, 2.8, -0.3)
    if where == "shield":  # left forearm, turned a little toward the camera
        return cf(-1.85, 2.6, -0.45, ry=deg(28))
    raise ValueError(where)


def lineup(everything, figures, path):
    """figures: [(tower, caption, rarity, held, tag)] side by side, each in its tower's armour."""
    clear_scene()
    coll = new_coll(path.stem)
    mann = mannequin()
    objs = []
    for i, (tkey, caption, rarity, held, tag) in enumerate(figures):
        meshes, kits = everything[tkey]
        meshes["__mannequin__"] = {"mesh": mann, "role": "cloth"}
        base = Matrix.Translation(((i - (len(figures) - 1) / 2) * 5.2 * STUD, 0, 0)) @ \
            Matrix.Rotation(math.radians(14), 4, "Z")
        arm = next(iter(kits["armour"]["variants"].values()))
        group = place_item(meshes, tkey, arm + ["__mannequin__"], rarity, base, kits["armour"], coll)
        for o in group:
            if "__mannequin__" in o.name:
                o.material_slots[0].material = mannequin_material()
        for kind, vid, where in held:
            group += place_item(meshes, tkey, kits[kind]["variants"][vid], rarity, base @ rb(hold(where)), kits[kind],
                                coll)
        lo, hi = world_bounds(group)
        objs += group
        cx = (lo.x + hi.x) / 2
        objs.append(label(caption, (cx, -0.6, lo.z - 0.12), 0.11, palette.RARITY_COLOUR[rarity], coll))
        objs.append(label(tag or rarity.upper(), (cx, -0.6, lo.z - 0.27), 0.08,
                          (255, 214, 120) if tag else (200, 195, 185), coll))
    stage(objs, path, samples=96)


def hero(everything):
    lineup(everything, [(t, f"{t.upper()}  {role.upper()}", r, held, "AFFINITY  " + r.upper())
                        for t, role, r, held in HEROES], RENDERS / "0_heroes.jpg")
    for n, (role, figs) in enumerate(ROLE_LINEUPS.items(), start=1):
        fig = []
        others = iter(("epic", "legendary", "rare"))
        for t, held in figs:
            aff = palette.AFFINITY[t] == role
            r = "mythic" if aff else next(others)
            fig.append((t, f"{role.upper()}  {t.upper()}", r, held, f"AFFINITY  {r.upper()}" if aff else None))
        lineup(everything, fig, RENDERS / f"0{n}_role_{role}.jpg")


_mann = None


def mannequin():
    """A grey blocky R15 stand-in (Blender metres) to hang armour on."""
    from gear import BODY, Part
    p = Part("mannequin", "cloth")
    for name, (c, s) in BODY.items():
        if name == "Head":
            p.box((1.0, 1.1, 1.0), _cfm(c), bevel=0.25, segments=3)
        else:
            p.box(tuple(x * 0.98 for x in s), _cfm(c), bevel=0.08, segments=2)
    bm = p.bm
    me = bpy.data.meshes.new("mannequin")
    bmesh.ops.transform(bm, matrix=Matrix.Scale(STUD, 4) @ AXES, verts=bm.verts)
    bm.to_mesh(me)
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(38))
    me.materials.append(None)
    return me


def _cfm(c):
    return Matrix.Translation(c)


def mannequin_material():
    if "mannequin" in bpy.data.materials:
        return bpy.data.materials["mannequin"]
    m = bpy.data.materials.new("mannequin")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.09, 0.09, 0.1, 1)
    bsdf.inputs["Roughness"].default_value = 0.7
    return m


def luau(v):
    if isinstance(v, dict):
        inner = ", ".join(f"{k} = {luau(x)}" if k.isidentifier() else f'["{k}"] = {luau(x)}' for k, x in v.items())
        return "{ " + inner + " }"
    if isinstance(v, (list, tuple)):
        return "{ " + ", ".join(luau(x) for x in v) + " }"
    if isinstance(v, str):
        return f'"{v}"'
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return f"{v:.4f}".rstrip("0").rstrip(".")
    return str(v)


def write_luau(manifest):
    """GearManifest.luau: parts (size, centre in the item frame, role) and
    kits (variants -> part names, flair CFrame) for each tower, plus the
    rarity paint table, so the game can build any item without guessing."""
    out = ROOT / "src" / "GearManifest.luau"
    out.parent.mkdir(exist_ok=True)
    lines = ["--!strict", "-- WRITTEN BY sandbox/ascension_gear/blender/build.py: don't edit by hand.",
             "-- Positions and sizes are studs in the item frame (weapons: grip centre, blade up +Y,",
             "-- front -Z) or the character frame (armour: default blocky R15, feet on y = 0).", "return {"]
    lines.append(f"\trarities = {luau(manifest['rarities'])},")
    lines.append("\t-- Every role has gear from every tower; a tower's affinity role gets the most variants")
    lines.append("\t-- and a small bonus to that role's main stat (a suggestion until the stat system exists).")
    lines.append(f"\taffinity = {luau(manifest['affinity'])},")
    lines.append(f"\taffinityBonus = {luau(manifest['affinity_bonus'])},")
    paint = {t: {r: {role: list(palette.paint(t, r, role)) for role in
                     ("blade", "trim", "grip", "body", "gem", "glow", "fur", "cloth")} for r in palette.RARITIES}
             for t in manifest["towers"]}
    lines.append(f"\tpaint = {luau(paint)},")
    lines.append("\ttowers = {")
    for t, d in manifest["towers"].items():
        lines.append(f"\t\t{t} = {{")
        lines.append(f"\t\t\ttitle = \"{d['title']}\",")
        lines.append("\t\t\tparts = {")
        for name, p in d["parts"].items():
            lines.append(f"\t\t\t\t{name} = {{ mesh = \"{p['name']}\", role = \"{p['role']}\", tris = {p['tris']}, "
                         f"size = Vector3.new({', '.join(luau(float(x)) for x in p['size'])}), "
                         f"centre = Vector3.new({', '.join(luau(float(x)) for x in p['centre'])}) }},")
        lines.append("\t\t\t},")
        lines.append("\t\t\tkits = {")
        for kind, k in d["kits"].items():
            fl = "nil"
            if k["flair"]:
                m = k["flair"]
                fl = ("CFrame.new(" + ", ".join(luau(float(x)) for x in
                                                (m[0][3], m[1][3], m[2][3], m[0][0], m[0][1], m[0][2], m[1][0],
                                                 m[1][1], m[1][2], m[2][0], m[2][1], m[2][2])) + ")")
            lines.append(f"\t\t\t\t{kind} = {{ frame = \"{k['frame']}\", flair = {fl}, "
                         f"variants = {luau(k['variants'])} }},")
        lines.append("\t\t\t},")
        lines.append("\t\t},")
    lines.append("\t},")
    lines.append("}")
    out.write_text("\n".join(lines) + "\n")
    print(f"[gear] wrote {out}")


if __name__ == "__main__":
    main()
