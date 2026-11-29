"""Organic models with baked PBR textures (entities, and anything that must
look sculpted rather than built from boxes).

The pipeline, all headless and deterministic:

  1. Sculpt: the form is laid down as metaball chains (tube, ball), each
     element tagged with the R15 part it belongs to. Metaballs melt into
     each other like clay, so joints, ribs and knuckles blend into one skin.
     Separate "families" (hands, face) are polygonised finer and fused in.
  2. High poly: one voxel remesh fuses everything into a single watertight
     surface, a light smooth takes the metaball ripple off, and then the
     surface detail (wrinkles, veins, pores, cloth folds) is displaced in.
     A few hundred thousand triangles; it never goes to Roblox.
  3. Low poly: the smooth (undisplaced) surface decimated to the game's
     budget, then cut into R15 parts by which tagged element each triangle
     is nearest. Each part keeps a hidden, shrunk-in lip of its neighbour's
     skin round the joint so bending opens no holes.
  4. UVs: every part unwrapped into one shared atlas.
  5. Bake (Cycles, selected to active): normal, base colour, roughness and
     ambient occlusion from the high poly onto the atlas. Colour is
     multiplied by the occlusion so creases stay dark under Roblox lighting.
     Written to assets/textures/<set>_{colour,normal,roughness,metalness}.png,
     which upload_assets.py uploads like any other texture set; the game
     wears them through one SurfaceAppearance (Surfaces.SPECS, baked = true).

Units are studs, Roblox axes (X right, Y up, Z back), same as kit.py.
"""

import math
import os
from pathlib import Path

import bpy  # bpy first: bmesh needs it when run as a module
import bmesh
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

ROOT = Path(__file__).resolve().parent.parent.parent
TEXTURES = ROOT / "assets" / "textures"

# Metaball calibration (stiffness 2, threshold 0.6): a lone ball's surface
# sits at 0.574 of its radius, a chain spaced at 0.4 x radius at 0.665.
BALL_K = 0.574
CHAIN_K = 0.665
CHAIN_STEP = 0.4


def V(t):
    return Vector(t)


class Element:
    __slots__ = ("co", "r", "part", "family", "scale", "rot", "negative")

    def __init__(self, co, r, part, family, scale, rot, negative):
        self.co, self.r, self.part, self.family = V(co), r, part, family
        self.scale, self.rot, self.negative = scale, rot, negative


class Sculpt:
    """A clay figure laid down as metaball elements. Every radius given is
    the radius of the finished surface, in studs."""

    def __init__(self):
        self.elements = []

    def ball(self, at, r, part, family="Body", scale=(1, 1, 1), rot=None, negative=False):
        """A lump of surface radius r (times scale per axis, rotated by rot,
        a Matrix or Quaternion)."""
        q = rot.to_quaternion() if isinstance(rot, Matrix) else (rot or Quaternion())
        self.elements.append(Element(at, r / BALL_K, part, family, tuple(scale), q, negative))

    def tag(self, at, r, part):
        """Claim the surface near `at` for `part` when the low poly is cut
        up (for pieces modelled another way: a hat, a sole), without adding
        any clay."""
        self.elements.append(Element(at, r / BALL_K, part, "_tag", (1, 1, 1), Quaternion(), False))

    def tube(self, a, b, r0, r1=None, part=None, family="Body", profile=None, flat=None):
        """A limb from a to b, its radius going r0 to r1 (or following
        profile, a list of (t, r) like kit.lathe). flat=(sx, sz) squashes
        the cross-section (sx across, sz front to back, in the tube's own
        frame: across = axis x world up, or world X for vertical tubes)."""
        a, b = V(a), V(b)
        r1 = r0 if r1 is None else r1
        prof = profile or [(0.0, r0), (1.0, r1)]
        length = (b - a).length
        scale, q = (1, 1, 1), Quaternion()
        if flat:
            ax = (b - a).normalized()
            across = ax.cross(Vector((0, 0, 1)))
            if across.length < 0.3:
                across = ax.cross(Vector((0, 1, 0)))
            across.normalize()
            depth = across.cross(ax).normalized()
            q = Matrix((across, ax, depth)).transposed().to_quaternion()
            scale = (flat[0], 1.0, flat[1])
        t = 0.0
        while True:
            r = _interp(prof, t)
            self.elements.append(Element(a.lerp(b, t), r / CHAIN_K, part, family, scale, q, False))
            if t >= 1.0:
                break
            step = CHAIN_STEP * (r / CHAIN_K) / max(length, 1e-6)
            t = min(1.0, t + step)

    def path(self, points, radii, part, family="Body"):
        """A tube through several points; radii per point."""
        for i in range(len(points) - 1):
            self.tube(points[i], points[i + 1], radii[i], radii[i + 1], part, family)

    # -- polygonise ------------------------------------------------------------

    def _family_mesh(self, family, res):
        mb = bpy.data.metaballs.new(family)
        mb.resolution = res
        mb.render_resolution = res
        mb.threshold = 0.6
        obj = bpy.data.objects.new(family, mb)
        bpy.context.collection.objects.link(obj)
        for e in self.elements:
            if e.family != family:
                continue
            el = mb.elements.new(type="ELLIPSOID" if e.scale != (1, 1, 1) else "BALL")
            el.co = e.co
            el.radius = e.r
            el.stiffness = 2.0
            el.use_negative = e.negative
            if e.scale != (1, 1, 1):
                el.size_x, el.size_y, el.size_z = e.scale
            el.rotation = e.rot
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        bpy.data.objects.remove(obj)
        bpy.data.metaballs.remove(mb)
        return me

    def build(self, res=None, voxel=0.02, smooth=6):
        """The fused, smoothed base surface (no detail yet) as a mesh object.
        res: {family: metaball resolution}."""
        res = res or {}
        bm = bmesh.new()
        for fam in sorted({e.family for e in self.elements if not e.family.startswith("_")}):
            me = self._family_mesh(fam, res.get(fam, 0.04))
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
        me = bpy.data.meshes.new("sculpt")
        bm.to_mesh(me)
        bm.free()
        obj = bpy.data.objects.new("sculpt", me)
        bpy.context.collection.objects.link(obj)
        rm = obj.modifiers.new("remesh", "REMESH")
        rm.mode = "VOXEL"
        rm.voxel_size = voxel
        rm.adaptivity = 0.0
        if smooth:
            sm = obj.modifiers.new("smooth", "LAPLACIANSMOOTH")
            sm.iterations = smooth
            sm.lambda_factor = 0.6
            sm.use_volume_preserve = True
        apply_modifiers(obj)
        return obj

    def nearest_part(self):
        """A function point -> part name: the tagged element whose surface
        is closest."""
        tagged = [e for e in self.elements if e.part and not e.negative]
        kd = KDTree(len(tagged))
        for i, e in enumerate(tagged):
            kd.insert(e.co, i)
        kd.balance()

        def which(p):
            best, bd = None, 1e9
            for co, i, d in kd.find_n(p, 12):
                e = tagged[i]
                surf = e.r * BALL_K * max(e.scale)
                score = d - surf
                if score < bd:
                    best, bd = e.part, score
            return best

        return which


def _interp(prof, t):
    for i in range(len(prof) - 1):
        t0, r0 = prof[i]
        t1, r1 = prof[i + 1]
        if t <= t1 or i == len(prof) - 2:
            u = 0.0 if t1 == t0 else max(0.0, min(1.0, (t - t0) / (t1 - t0)))
            u = u * u * (3 - 2 * u)
            return r0 + (r1 - r0) * u
    return prof[-1][1]


# -- modifiers and copies -------------------------------------------------------

def apply_modifiers(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    old = obj.data
    obj.modifiers.clear()
    obj.data = me
    bpy.data.meshes.remove(old)
    return obj


def copy(obj, name):
    o = bpy.data.objects.new(name, obj.data.copy())
    o.matrix_world = obj.matrix_world.copy()
    bpy.context.collection.objects.link(o)
    return o


def texture(name, kind, **props):
    """A legacy procedural texture for the Displace modifier."""
    tex = bpy.data.textures.new(name, kind)
    for k, v in props.items():
        setattr(tex, k, v)
    return tex


def displace(obj, tex, strength, mid=0.5, vgroup=None, coords="LOCAL"):
    """Push the surface out along its normals by a procedural texture."""
    m = obj.modifiers.new(tex.name, "DISPLACE")
    m.texture = tex
    m.strength = strength
    m.mid_level = mid
    m.texture_coords = coords
    if vgroup:
        m.vertex_group = vgroup
    return m


def weight_group(obj, name, fn):
    """A vertex group weighted by fn(co, normal) in 0..1."""
    g = obj.vertex_groups.new(name=name)
    me = obj.data
    for v in me.vertices:
        w = fn(v.co, v.normal)
        if w > 0.0:
            g.add([v.index], min(1.0, w), "REPLACE")
    return g


def decimate(obj, tris):
    """Collapse obj (in place) down to about `tris` triangles."""
    obj.data.calc_loop_triangles()
    now = len(obj.data.loop_triangles)
    if now > tris:
        m = obj.modifiers.new("dec", "DECIMATE")
        m.decimate_type = "COLLAPSE"
        m.ratio = tris / now
        m.use_collapse_triangulate = True
        apply_modifiers(obj)
    return obj


# -- cutting the low poly into parts ------------------------------------------------

def split_parts(low, which, joints, lip=0.35, shrink=0.02, extra=None):
    """Cut low (a UV'd mesh object) into {part: bmesh}, each triangle going to
    which(centroid). joints: [(parent, child, point)]: each side also gets
    the other's skin within `lip` studs of the joint, shrunk `shrink` in, so
    a bent joint never shows a hole. extra(part, centroid) may move a
    triangle to another part (a face plate, say)."""
    me = low.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.normal_update()
    uv = bm.loops.layers.uv.active
    owner = {}
    for f in bm.faces:
        c = f.calc_center_median()
        p = which(c)
        if extra:
            p = extra(p, c, f.normal) or p
        owner[f.index] = p
    out = {}

    def put(part, f, inset):
        dst = out.get(part)
        if dst is None:
            dst = out[part] = bmesh.new()
            dst.loops.layers.uv.new("UVMap")
        duv = dst.loops.layers.uv.active
        vs = [dst.verts.new(l.vert.co - l.vert.normal * inset) for l in f.loops]
        nf = dst.faces.new(vs)
        for l, src in zip(nf.loops, f.loops):
            l[duv].uv = src[uv].uv

    for f in bm.faces:
        put(owner[f.index], f, 0.0)
    for parent, child, at in joints:
        at = V(at)
        for f in bm.faces:
            o = owner[f.index]
            if o not in (parent, child):
                continue
            if (f.calc_center_median() - at).length < lip:
                put(child if o == parent else parent, f, shrink)
    for b in out.values():
        bmesh.ops.remove_doubles(b, verts=b.verts, dist=1e-6)
    bm.free()
    return out


# -- UVs ------------------------------------------------------------------------------

def unwrap(obj, angle=66, margin=0.004):
    """Smart-project obj into one atlas (0..1), islands packed tight."""
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=margin, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=margin, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


# -- baking ---------------------------------------------------------------------------

def _image(name, size, data=False):
    img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=data)
    if data:
        img.colorspace_settings.name = "Non-Color"
    return img


def _bake_target(low, img):
    mat = low.data.materials[0] if low.data.materials else None
    if mat is None:
        mat = bpy.data.materials.new("bake_target")
        low.data.materials.append(mat)
    mat.use_nodes = True
    nt = mat.node_tree
    node = nt.nodes.get("bake_tex") or nt.nodes.new("ShaderNodeTexImage")
    node.name = "bake_tex"
    node.image = img
    for n in nt.nodes:
        n.select = False
    node.select = True
    nt.nodes.active = node


def _setup_cycles(samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = False
    sc.render.bake.margin = 6
    sc.render.bake.margin_type = "EXTEND"


def bake(low, highs, set_name, size=1024, extrusion=0.04, ray=0.12, ao_samples=64, ao_strength=0.85,
         metal=0.0):
    """metal: one metalness for the whole set, or None to bake each high
    material's own Metallic (a node tree or value)."""
    """Bake highs onto low's atlas. Each high object's material is a
    Principled BSDF whose Base Color / Roughness may be any node tree
    (organic.skin_material etc.). Writes the four PNGs of `set_name`."""
    _setup_cycles(1)
    TEXTURES.mkdir(parents=True, exist_ok=True)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for h in highs:
        h.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    common = dict(use_selected_to_active=True, cage_extrusion=extrusion, max_ray_distance=ray, margin=6)

    def run(kind, img, **kw):
        _bake_target(low, img)
        bpy.ops.object.bake(type=kind, **common, **kw)
        return np.array(img.pixels[:], dtype=np.float32).reshape(size, size, 4)

    normal = run("NORMAL", _image(f"{set_name}_n", size, True), normal_space="TANGENT")
    # Cycles' diffuse colour is base colour x (1 - metallic): bake the base
    # colour with metallic off, or bare metal comes out black.
    saved = []
    for h in highs:
        for mat in h.data.materials:
            bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            m = bsdf.inputs["Metallic"]
            src = m.links[0].from_socket if m.is_linked else None
            for l in list(m.links):
                mat.node_tree.links.remove(l)
            saved.append((mat, m, src, m.default_value))
            m.default_value = 0.0
    colour = run("DIFFUSE", _image(f"{set_name}_c", size), pass_filter={"COLOR"})
    for mat, m, src, v in saved:
        m.default_value = v
        if src is not None:
            mat.node_tree.links.new(src, m)
    rough = run("ROUGHNESS", _image(f"{set_name}_r", size, True))
    bpy.context.scene.cycles.samples = ao_samples
    ao = run("AO", _image(f"{set_name}_ao", size, True))
    bpy.context.scene.cycles.samples = 1
    metal_map = None
    if metal is None:  # each high material's own Metallic, carried through emission
        undo = []
        for h in highs:
            for mat in h.data.materials:
                bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
                m = bsdf.inputs["Metallic"]
                src = m.links[0].from_socket if m.is_linked else None
                ec, es = bsdf.inputs["Emission Color"], bsdf.inputs["Emission Strength"]
                undo.append((ec, tuple(ec.default_value), es, es.default_value))
                if src is not None:
                    mat.node_tree.links.new(src, ec)
                else:
                    v = m.default_value
                    ec.default_value = (v, v, v, 1.0)
                es.default_value = 1.0
        metal_map = run("EMIT", _image(f"{set_name}_m", size, True))[..., :3]
        for ec, c, es, v in undo:
            for l in list(ec.links):
                l.id_data.links.remove(l)
            ec.default_value, es.default_value = c, v

    occl = 1.0 - ao_strength * (1.0 - ao[..., :3].mean(axis=2, keepdims=True))
    col = colour[..., :3] * occl  # colour is stored sRGB in the image buffer? see _save
    rough_out = np.clip(rough[..., :3] + 0.12 * (1.0 - occl), 0, 1)
    paths = {}
    paths["colour"] = _save(f"{set_name}_colour", col, srgb=True)
    paths["normal"] = _save(f"{set_name}_normal", normal[..., :3], srgb=False)
    paths["roughness"] = _save(f"{set_name}_roughness", rough_out, srgb=False)
    paths["metalness"] = _save(f"{set_name}_metalness", metal_map if metal_map is not None else np.full_like(col, metal), srgb=False)
    return paths


def _save(name, rgb, srgb):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name + "_out", w, h, alpha=False)
    img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[..., :3] = np.clip(rgb, 0, 1)
    img.pixels[:] = rgba.ravel()
    path = TEXTURES / f"{name}.png"
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()
    print(f"[organic] wrote {path}")
    return path


# -- procedural materials for the high poly -----------------------------------------

def principled(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    return mat, nt, bsdf


def srgb(c):
    out = []
    for x in c[:3]:
        x = x / 255 if x > 1 else x
        out.append(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def ramp(nt, stops, fac):
    """A colour ramp node fed by fac; stops = [(pos, rgb 0-255)]."""
    r = nt.nodes.new("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    while len(els) > 1:
        els.remove(els[-1])
    els[0].position, els[0].color = stops[0][0], srgb(stops[0][1])
    for pos, c in stops[1:]:
        e = els.new(pos)
        e.color = srgb(c)
    nt.links.new(fac, r.inputs["Fac"])
    return r


def noise(nt, scale, detail=6.0, rough=0.6, coord=None):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    if coord is not None:
        nt.links.new(coord, n.inputs["Vector"])
    return n


def voronoi(nt, scale, feature="DISTANCE_TO_EDGE", coord=None):
    n = nt.nodes.new("ShaderNodeTexVoronoi")
    n.feature = feature
    n.inputs["Scale"].default_value = scale
    if coord is not None:
        nt.links.new(coord, n.inputs["Vector"])
    return n


def math_node(nt, op, a, b=None, clamp=True):
    m = nt.nodes.new("ShaderNodeMath")
    m.operation = op
    m.use_clamp = clamp
    for i, x in enumerate((a, b)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            m.inputs[i].default_value = x
        else:
            nt.links.new(x, m.inputs[i])
    return m.outputs[0]


def mix(nt, a, b, fac, blend="MIX"):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = blend
    for sock, x in (("A", a), ("B", b)):
        s = m.inputs[sock] if sock in m.inputs else None
        s = [i for i in m.inputs if i.name == sock and i.type == "RGBA"][0]
        if isinstance(x, tuple):
            s.default_value = x
        else:
            nt.links.new(x, s)
    f = m.inputs["Factor"]
    if isinstance(fac, (int, float)):
        f.default_value = fac
    else:
        nt.links.new(fac, f)
    return [o for o in m.outputs if o.type == "RGBA"][0]


def set_material(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


# -- preview ---------------------------------------------------------------------------

def textured_material(set_name, name=None):
    """A Principled material wearing a baked set (for previews)."""
    mat, nt, bsdf = principled(name or f"{set_name}_preview")
    for m, sock, data in (("colour", "Base Color", False), ("roughness", "Roughness", True), ("metalness", "Metallic", True)):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(str(TEXTURES / f"{set_name}_{m}.png"), check_existing=True)
        if data:
            t.image.colorspace_settings.name = "Non-Color"
        out = t.outputs["Color"]
        if m != "colour":
            sep = nt.nodes.new("ShaderNodeSeparateColor")
            nt.links.new(out, sep.inputs[0])
            out = sep.outputs[0]
        nt.links.new(out, bsdf.inputs[sock])
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(str(TEXTURES / f"{set_name}_normal.png"), check_existing=True)
    t.image.colorspace_settings.name = "Non-Color"
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(t.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def kit_object(kmesh, name=None, subdivide=0):
    """A kit.Mesh's geometry (studs) as a scene object, optionally smoothed
    by subdivision (for a high poly)."""
    me = bpy.data.meshes.new(name or kmesh.name)
    kmesh.bm.to_mesh(me)
    obj = bpy.data.objects.new(name or kmesh.name, me)
    bpy.context.collection.objects.link(obj)
    if subdivide:
        m = obj.modifiers.new("sub", "SUBSURF")
        m.levels = subdivide
        m.render_levels = subdivide
        apply_modifiers(obj)
    return obj


def join(objs, name):
    """One new mesh object holding all of objs' geometry (they're kept)."""
    bm = bmesh.new()
    for o in objs:
        bm.from_mesh(o.data)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    return obj


def remesh(obj, voxel):
    m = obj.modifiers.new("rm", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    return apply_modifiers(obj)


def stretched_coords(name, scale):
    """An empty to sample a displacement texture through (Displace
    texture_coords OBJECT): scale (x, y, z) stretches the pattern, e.g.
    (3, 0.3, 3) for folds running round a vertical limb."""
    e = bpy.data.objects.new(name, None)
    e.scale = scale
    bpy.context.collection.objects.link(e)
    return e


# -- props: kit meshes with a baked wear pass ---------------------------------------------

def _edge_and_cavity(nt, radius=0.03):
    """(edge, cavity) sockets in 0..1: edge from a Bevel node (sharp corners
    worn bright), cavity from an AO node (grime gathers in the gaps)."""
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = radius
    bev.samples = 8
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    nt.links.new(bev.outputs["Normal"], dot.inputs[0])
    nt.links.new(geo.outputs["Normal"], dot.inputs[1])
    edge = math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", 1.0, dot.outputs["Value"]), 12.0)
    ao = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.25
    ao.samples = 16
    cav = math_node(nt, "SUBTRACT", 1.0, ao.outputs["AO"])
    return edge, cav


def _float_mix(nt, a, b, fac):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "FLOAT"
    for i, x in ((2, a), (3, b), (0, fac)):
        if isinstance(x, (int, float)):
            m.inputs[i].default_value = x
        else:
            nt.links.new(x, m.inputs[i])
    return m.outputs[0]


def wear_material(look, colour, seed=0):
    """A worn, real-world version of a kit look for baking: paint chipped
    to bare steel on the edges, grime in the gaps, yellowed plastic,
    tarnished gilt, stained paper..."""
    mat, nt, bsdf = principled(f"wear_{look}_{seed}")
    tc = nt.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    off = nt.nodes.new("ShaderNodeVectorMath")
    off.operation = "ADD"
    off.inputs[1].default_value = (seed * 3.1, seed * 1.7, seed * 2.3)
    nt.links.new(tc, off.inputs[0])
    tc = off.outputs[0]
    edge, cav = _edge_and_cavity(nt)
    base = srgb(colour)
    big = noise(nt, 2.0, 6, 0.6, tc)
    fine = noise(nt, 18.0, 4, 0.7, tc)
    vary = ramp(nt, [(0.3, tuple(int(c * 0.82) for c in colour)), (0.7, tuple(min(255, int(c * 1.1)) for c in colour))],
                big.outputs["Fac"]).outputs["Color"]
    grime_col = srgb((26, 22, 17))
    rough = 0.6
    metal = 0.0
    col = vary
    if look in ("painted_metal", "steel_plate"):
        chip_n = noise(nt, 9.0, 8, 0.75, tc)
        chips = math_node(nt, "MULTIPLY", edge, ramp(nt, [(0.35, (40, 40, 40)), (0.6, (255, 255, 255))], chip_n.outputs["Fac"]).outputs["Color"])
        rust_n = noise(nt, 5.0, 8, 0.7, tc)
        rust = ramp(nt, [(0.62, (0, 0, 0)), (0.72, (255, 255, 255))], rust_n.outputs["Fac"]).outputs["Color"]
        col = mix(nt, col, srgb((92, 54, 30)), rust)
        col = mix(nt, col, srgb((150, 146, 138)), chips)
        rough_s = _float_mix(nt, 0.55, 0.35, chips)
        rough_s = _float_mix(nt, rough_s, 0.9, rust)
        metal = _float_mix(nt, 0.0, 1.0, chips)
        rough = rough_s
    elif look == "brushed_metal":
        streak = nt.nodes.new("ShaderNodeTexNoise")
        streak.inputs["Scale"].default_value = 40
        sc = nt.nodes.new("ShaderNodeMapping")
        sc.inputs["Scale"].default_value = (1, 1, 40)
        nt.links.new(tc, sc.inputs["Vector"])
        nt.links.new(sc.outputs["Vector"], streak.inputs["Vector"])
        col = mix(nt, col, tuple(c * 0.75 for c in base[:3]) + (1,), math_node(nt, "MULTIPLY", streak.outputs["Fac"], 0.6))
        tarnish = ramp(nt, [(0.45, (0, 0, 0)), (0.75, (200, 200, 200))], big.outputs["Fac"]).outputs["Color"]
        col = mix(nt, col, srgb((70, 62, 48)), tarnish)
        rough = _float_mix(nt, 0.32, 0.6, tarnish)
        metal = 1.0
    elif look == "rust":
        r2 = noise(nt, 7.0, 10, 0.8, tc)
        col = mix(nt, col, ramp(nt, [(0.3, (60, 34, 20)), (0.55, (112, 60, 30)), (0.8, (150, 92, 50))], r2.outputs["Fac"]).outputs["Color"],
                  ramp(nt, [(0.35, (0, 0, 0)), (0.6, (255, 255, 255))], big.outputs["Fac"]).outputs["Color"])
        col = mix(nt, col, srgb((150, 140, 128)), math_node(nt, "MULTIPLY", edge, 0.7))
        rough = 0.85
        metal = _float_mix(nt, 0.3, 0.9, edge)
    elif look == "worn_plastic":
        yellow = ramp(nt, [(0.4, (0, 0, 0)), (0.8, (120, 120, 120))], big.outputs["Fac"]).outputs["Color"]
        col = mix(nt, col, tuple(min(1.0, c * 1.25 + 0.02) for c in base[:3]) + (1,), math_node(nt, "MULTIPLY", edge, 0.5))
        col = mix(nt, col, srgb((150, 130, 80)), math_node(nt, "MULTIPLY", yellow, 0.35), blend="OVERLAY")
        scratch = ramp(nt, [(0.49, (0, 0, 0)), (0.5, (255, 255, 255)), (0.51, (0, 0, 0))], fine.outputs["Fac"]).outputs["Color"]
        col = mix(nt, col, tuple(min(1.0, c * 1.5 + 0.04) for c in base[:3]) + (1,), math_node(nt, "MULTIPLY", scratch, 0.5))
        rough = _float_mix(nt, 0.38, 0.7, fine.outputs["Fac"])
    elif look == "rubber":
        rough = 0.92
    elif look == "paper":
        stain = noise(nt, 3.0, 8, 0.7, tc)
        col = mix(nt, col, srgb((150, 118, 70)), ramp(nt, [(0.55, (0, 0, 0)), (0.8, (180, 180, 180))], stain.outputs["Fac"]).outputs["Color"])
        lines = nt.nodes.new("ShaderNodeTexWave")
        lines.wave_type = "BANDS"
        lines.bands_direction = "Z"
        lines.inputs["Scale"].default_value = 14.0
        lines.inputs["Distortion"].default_value = 0.6
        dots = noise(nt, 60.0, 2, 0.5, tc)
        ink = math_node(nt, "MULTIPLY", ramp(nt, [(0.85, (0, 0, 0)), (0.95, (255, 255, 255))], lines.outputs["Fac"]).outputs["Color"],
                        ramp(nt, [(0.45, (0, 0, 0)), (0.6, (255, 255, 255))], dots.outputs["Fac"]).outputs["Color"])
        nt.links.new(tc, lines.inputs["Vector"])
        col = mix(nt, col, srgb((40, 36, 34)), math_node(nt, "MULTIPLY", ink, 0.8))  # typed lines, faded
        rough = 0.95
    elif look == "foil":  # old gilt: bright on the high points, tarnished black-green in the hollows
        col = mix(nt, col, srgb((70, 54, 24)), math_node(nt, "MULTIPLY", cav, 1.2))
        col = mix(nt, col, srgb((240, 210, 130)), math_node(nt, "MULTIPLY", edge, 0.8))
        rough = _float_mix(nt, 0.3, 0.7, math_node(nt, "MULTIPLY", cav, 1.2))
        metal = _float_mix(nt, 1.0, 0.4, math_node(nt, "MULTIPLY", cav, 1.2))
        cav = math_node(nt, "MULTIPLY", cav, 0.4)  # gentler grime below: the tarnish is the grime
    elif look in ("wood", "cardboard", "fabric", "suit", "carpet", "concrete", "plaster", "wallpaper", "ceiling"):
        rough = 0.85
    # grime in every crevice, and dust settled on top
    col = mix(nt, col, grime_col, math_node(nt, "MULTIPLY", cav, 1.6))
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], sep.inputs[0])
    up = math_node(nt, "MULTIPLY", sep.outputs["Z"], 0.25)  # objects are in Blender space here (Z up)
    col = mix(nt, col, srgb((110, 102, 88)), math_node(nt, "MULTIPLY", up, ramp(nt, [(0.4, (0, 0, 0)), (0.7, (255, 255, 255))], fine.outputs["Fac"]).outputs["Color"]))
    nt.links.new(col, bsdf.inputs["Base Color"])
    for sock, v in (("Roughness", rough), ("Metallic", metal)):
        if isinstance(v, (int, float)):
            bsdf.inputs[sock].default_value = v
        else:
            nt.links.new(v, bsdf.inputs[sock])
    return mat


SKIP_BAKE = {"glass", "neon"}


def bake_kit(meshes, set_name, size=512, dents=0.004):
    """Give a kit prop one baked atlas: every mesh (except glass and neon)
    is unwrapped together, a finely subdivided, lightly dented copy wears
    a worn material (wear_material) and is baked down. Sets keep_uv and
    the surface on each baked mesh. The meshes must already be triangulated
    (kit.finish does this). Geometry is in studs, Roblox axes."""
    todo = [m for m in meshes if m.look_name not in SKIP_BAKE]
    objs = []
    for m in todo:
        me = bpy.data.meshes.new(m.name)
        m.bm.to_mesh(me)
        o = bpy.data.objects.new(m.name, me)
        bpy.context.collection.objects.link(o)
        # Roblox (x, y, z) -> Blender-ish Z up, so "up" in the materials means up
        o.data.transform(Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))))
        objs.append(o)
    low = join(objs, f"{set_name}_low")
    unwrap(low, angle=50, margin=0.006)
    highs = []
    for i, (m, o) in enumerate(zip(todo, objs)):
        sub = o.modifiers.new("sub", "SUBSURF")
        sub.subdivision_type = "SIMPLE"
        sub.levels = sub.render_levels = 3
        apply_modifiers(o)
        tex = texture(f"dent_{i}", "CLOUDS", noise_scale=0.08, noise_depth=3)
        displace(o, tex, dents)
        apply_modifiers(o)
        set_material(o, wear_material(m.look_name, m.look["colour"], seed=i))
        highs.append(o)
    bake(low, highs, set_name, size=size, extrusion=0.02, ray=0.06, ao_samples=32, ao_strength=0.7, metal=None)
    # Copy the atlas back onto each kit mesh, face by face (same order).
    lm = low.data
    uvl = lm.uv_layers.active.data
    f = 0
    for m in todo:
        uv = m.bm.loops.layers.uv.verify()
        m.bm.faces.ensure_lookup_table()
        for face in m.bm.faces:
            poly = lm.polygons[f]
            for loop, li in zip(face.loops, poly.loop_indices):
                loop[uv].uv = uvl[li].uv
            f += 1
        m.keep_uv = True
        m.look["surface"] = f"SHIFT_Bake_{set_name.removeprefix('bake_')}"
    for o in objs + [low]:
        bpy.data.objects.remove(o)
