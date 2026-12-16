"""Toon look for Roblox (v2, 16 Dec): bake shading into the mesh itself.

Why: in game, Astra builds the gear as MeshParts painted with one flat colour,
and every store, bag and chest preview is a ViewportFrame, which has one
light, no reflections and no shadows. So whatever the Blender renders got
from lights and reflections is gone. This module puts the shading into the
mesh, where every renderer keeps it:

* vertex colours (greyscale): ambient occlusion, darker creases, bright
  bevelled edges and a soft top light. Roblox multiplies vertex colours by
  the MeshPart's Color, so the paint table (palette.py) still picks the
  colour per rarity and the mesh stays shared by all five rarities.
* an inverted-hull outline: a slightly fatter copy of the part with its
  faces flipped and painted black. With back-face culling (Roblox's
  default) only its far side shows, as a dark rim around the silhouette,
  in a ViewportFrame and in the world alike. Glow parts get none.
* box-projected UVs (1 tile = 4 studs), so Roblox materials and any later
  SurfaceAppearance have something to map onto.

All in the part's own bmesh, after it is triangulated and its normals are
final, so FBX, manifest and Luau geometry all agree.
"""

import math
import random

import bpy  # noqa: F401
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUTLINE_BLACK = (0.05, 0.04, 0.06, 1.0)
NO_OUTLINE = {"glow"}
RAYS = 20


def _hemisphere(n, k):
    rnd = random.Random(5)
    dirs = []
    for i in range(k):
        u, v = (i + rnd.random()) / k, rnd.random()
        r, a = math.sqrt(u), 2 * math.pi * v
        dirs.append((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1 - u))))
    return dirs


_DIRS = _hemisphere(None, RAYS)


def _smooth_normals(bm):
    """Vertex normals averaged over every vertex at the same spot (hard edges
    and split seams included), so the hull never cracks open."""
    buckets = {}
    for v in bm.verts:
        key = tuple(round(c, 4) for c in v.co)
        buckets.setdefault(key, Vector()).__iadd__(sum((f.normal * f.calc_area() for f in v.link_faces), Vector()))
    out = {}
    for v in bm.verts:
        n = buckets[tuple(round(c, 4) for c in v.co)]
        out[v] = n.normalized() if n.length > 1e-9 else Vector((0, 1, 0))
    return out


def bake(bm, role, size):
    """Shade, UV and outline one prepared (triangulated) part in place.
    size: the part's largest extent in studs. Returns extra triangle count."""
    # Layers first: adding a layer later would invalidate face references.
    bm.faces.layers.int.get("hull") or bm.faces.layers.int.new("hull")
    bm.faces.layers.float.get("hull_width") or bm.faces.layers.float.new("hull_width")
    bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")
    bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    normals = _smooth_normals(bm)
    reach = max(0.25, min(1.2, size * 0.35))

    # Ambient occlusion per vertex (self only: parts are shared by many items).
    ao = {}
    for v in bm.verts:
        n = normals[v]
        t = n.orthogonal().normalized()
        b = n.cross(t)
        origin = v.co + n * 0.004
        hit = 0
        for x, y, z in _DIRS:
            d = t * x + b * y + n * z
            loc, _, _, dist = tree.ray_cast(origin, d, reach)
            if loc is not None:
                hit += 1.0 - (dist / reach) ** 2 * 0.6
        ao[v] = 1.0 - hit / RAYS

    # Edge sharpness per vertex: convex edges light up, concave ones darken.
    convex, concave = {}, {}
    for v in bm.verts:
        cx = cc = 0.0
        for e in v.link_edges:
            if len(e.link_faces) != 2:
                continue
            a = e.calc_face_angle_signed(0.0)
            if a > 0:
                cx += a
            else:
                cc -= a
        convex[v] = min(1.0, cx / (math.pi * 0.55))
        concave[v] = min(1.0, cc / (math.pi * 0.5))

    col = bm.loops.layers.color.get("Col") or bm.loops.layers.color.new("Col")
    uv = bm.loops.layers.uv.get("UVMap") or bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        fn = f.normal
        ax = max(range(3), key=lambda i: abs(fn[i]))
        u_i, v_i = [(1, 2), (0, 2), (0, 1)][ax]
        for lp in f.loops:
            v = lp.vert
            shade = 0.5 + 0.5 * ao[v]                 # occlusion
            shade *= 1.0 - 0.3 * concave[v]           # creases
            shade += 0.07 * normals[v].y              # soft top light
            shade += (1.0 - shade) * 0.85 * convex[v]  # bright bevels
            shade = max(0.32, min(1.0, shade))
            if role in NO_OUTLINE:
                shade = 1.0  # glow parts render as Neon: keep them flat and bright
            lp[col] = (shade, shade, shade * 1.02 if shade < 0.7 else shade, 1.0)
            lp[uv].uv = (v.co[u_i] / 4.0, v.co[v_i] / 4.0)

    if role in NO_OUTLINE:
        return 0
    # Inverted hull: copy, push out along the smooth normal, flip, paint black.
    width = max(0.03, min(0.07, size * 0.012))
    faces = list(bm.faces)
    hull = bm.faces.layers.int["hull"]
    copy = {}
    for v in list(bm.verts):
        copy[v] = bm.verts.new(v.co + normals[v] * width)
    added = 0
    for f in faces:
        vs = [copy[lp.vert] for lp in reversed(f.loops)]
        try:
            nf = bm.faces.new(vs)
        except ValueError:
            continue
        nf.smooth = True
        nf[hull] = 1
        for lp in nf.loops:
            lp[col] = OUTLINE_BLACK
            lp[uv].uv = (0.0, 0.0)
        added += 1
    bm.normal_update()
    width_layer = bm.faces.layers.float["hull_width"]
    for f in bm.faces:
        f[width_layer] = width
    return added
