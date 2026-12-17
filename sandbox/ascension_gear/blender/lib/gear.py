"""Modelling kit for ASCENSION equipment (weapons, shields, staffs, armour).

Everything is authored in ROBLOX STUDS and Roblox axes, like SHIFT's kit:

    X right, Y up, Z back (the front of an item faces -Z), 1 unit = 1 stud.

Weapons are modelled in their ITEM FRAME: the origin is the centre of the
grip (where the hand holds), the blade or head points up +Y, the flat of a
blade faces the camera (-Z). Armour is modelled in a CHARACTER FRAME around a
default-scale blocky R15 body standing on y = 0 (see BODY below).

Each Part is one MeshPart with one paint ROLE (blade, trim, grip, body, gem,
glow, fur, cloth). Rarity and tower never change the mesh: the game paints
every part from palette.py by (tower, rarity, role). That is where most of
the variety comes from: one mesh, five rarities.
"""

import math

import bpy  # noqa: F401  (bmesh needs bpy loaded first)
import bmesh
from mathutils import Matrix, Vector

ROLES = ("blade", "trim", "grip", "body", "gem", "glow", "fur", "cloth", "linen", "ebony", "hide")

# Default-scale blocky R15 body (studs, centres and sizes), feet on y = 0.
BODY = {
    "Head": ((0, 4.65, 0), (1.2, 1.2, 1.2)),
    "UpperTorso": ((0, 3.2, 0), (2.0, 1.6, 1.0)),
    "LowerTorso": ((0, 2.2, 0), (2.0, 0.4, 1.0)),
    "LeftUpperArm": ((-1.5, 3.4, 0), (1.0, 1.2, 1.0)),
    "RightUpperArm": ((1.5, 3.4, 0), (1.0, 1.2, 1.0)),
    "LeftLowerArm": ((-1.5, 2.5, 0), (1.0, 1.0, 1.0)),
    "RightLowerArm": ((1.5, 2.5, 0), (1.0, 1.0, 1.0)),
    "LeftUpperLeg": ((-0.5, 1.45, 0), (1.0, 1.1, 1.0)),
    "RightUpperLeg": ((0.5, 1.45, 0), (1.0, 1.1, 1.0)),
    "LeftLowerLeg": ((-0.5, 0.55, 0), (1.0, 1.1, 1.0)),
    "RightLowerLeg": ((0.5, 0.55, 0), (1.0, 1.1, 1.0)),
}


def cf(x=0.0, y=0.0, z=0.0, rx=0.0, ry=0.0, rz=0.0, s=1.0):
    """Like Roblox CFrame.new(x, y, z) * CFrame.Angles(rx, ry, rz), plus a uniform scale."""
    rot = (Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rz, 4, "Z"))
    return Matrix.Translation((x, y, z)) @ rot @ Matrix.Scale(s, 4)


def deg(d):
    return math.radians(d)


def lerp(a, b, t):
    return a + (b - a) * t


def smooth_profile(points, t):
    """Piecewise-linear lookup: points [(t, value)] sorted by t."""
    if t <= points[0][0]:
        return points[0][1]
    for (t0, v0), (t1, v1) in zip(points, points[1:]):
        if t <= t1:
            k = (t - t0) / (t1 - t0) if t1 > t0 else 0
            k = k * k * (3 - 2 * k)
            return lerp(v0, v1, k)
    return points[-1][1]


def _bevel_all(bm, amount, segments=1):
    if amount > 0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=amount, segments=segments, profile=0.5,
                        affect="EDGES", clamp_overlap=True)


def _bevel_sharp(bm, amount, angle=45, segments=1):
    if amount > 0:
        bm.normal_update()
        edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(angle)]
        if edges:
            bmesh.ops.bevel(bm, geom=edges, offset=amount, segments=segments, profile=0.5,
                            affect="EDGES", clamp_overlap=True)


class Part:
    """One MeshPart: geometry in studs and one paint role."""

    def __init__(self, name, role):
        if role not in ROLES:
            raise ValueError(f"{name}: unknown role {role}")
        self.name = name
        self.role = role
        self.bm = bmesh.new()
        self.meta = {}

    def _add(self, other, at=None):
        if at is not None:
            bmesh.ops.transform(other, matrix=at, verts=other.verts)
        tmp = bpy.data.meshes.new("tmp")
        other.to_mesh(tmp)
        self.bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
        other.free()
        return self

    # -- primitives ----------------------------------------------------------

    def box(self, size, at=None, bevel=0.03, segments=1):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
        _bevel_all(bm, min(bevel, min(size) * 0.45), segments)
        return self._add(bm, at)

    def cyl(self, length, r1, at=None, r2=None, segments=12, bevel=0.02):
        """Cylinder (or cone) along Y, centred."""
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=r1,
                              radius2=r1 if r2 is None else r2, depth=length)
        bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(-math.pi / 2, 3, "X"))
        _bevel_sharp(bm, min(bevel, r1 * 0.3, length * 0.3), 60)
        return self._add(bm, at)

    def ball(self, radius, at=None, segments=12, scale=(1, 1, 1)):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=max(6, segments // 2), radius=radius)
        bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
        return self._add(bm, at)

    def gem(self, radius, length, at=None, sides=6):
        """Faceted crystal (two pyramids) along Y."""
        bm = bmesh.new()
        ring = [bm.verts.new((radius * math.cos(2 * math.pi * i / sides), 0,
                              radius * math.sin(2 * math.pi * i / sides))) for i in range(sides)]
        top = bm.verts.new((0, length * 0.6, 0))
        bot = bm.verts.new((0, -length * 0.4, 0))
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((ring[i], ring[j], top))
            bm.faces.new((ring[j], ring[i], bot))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def torus(self, major, minor, at=None, segments=24, sides=8, arc=360.0, flat=1.0):
        """Ring around the Y axis (lies flat in XZ). arc < 360 leaves it open."""
        bm = bmesh.new()
        closed = arc >= 359.9
        n = segments if closed else segments + 1
        rings = []
        for i in range(n):
            a = math.radians(arc) * i / segments
            ring = []
            for j in range(sides):
                b = 2 * math.pi * j / sides
                r = major + minor * math.cos(b)
                ring.append(bm.verts.new((r * math.cos(a), minor * math.sin(b) * flat, r * math.sin(a))))
            rings.append(ring)
        for i in range(n if closed else n - 1):
            a, b = rings[i], rings[(i + 1) % n]
            for j in range(sides):
                k = (j + 1) % sides
                bm.faces.new((a[j], b[j], b[k], a[k]))
        if not closed:
            bm.faces.new(rings[0])
            bm.faces.new(list(reversed(rings[-1])))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def revolve(self, profile, at=None, segments=16, scale=(1.0, 1.0), cap=True, arc=360.0, lobes=None):
        """Lathe around Y: profile [(y, radius)] bottom to top. A radius of 0 is
        a pole. scale squashes the cross-section (x, z). lobes=(n, depth)
        ripples the radius n times around (lobed pommels, fluted helmets)."""
        bm = bmesh.new()
        closed = arc >= 359.9
        n = segments if closed else segments + 1
        rings = []
        for y, r in profile:
            if r <= 1e-5:
                rings.append([bm.verts.new((0, y, 0))])
                continue
            ring = []
            for i in range(n):
                a = math.radians(arc) * i / segments - (0 if closed else math.radians(arc) / 2) - math.pi / 2
                rr = r
                if lobes:
                    rr = r * (1 + lobes[1] * math.cos(a * lobes[0]))
                ring.append(bm.verts.new((rr * math.cos(a) * scale[0], y, rr * math.sin(a) * scale[1])))
            rings.append(ring)
        for ra, rb in zip(rings, rings[1:]):
            if len(ra) == 1 and len(rb) == 1:
                continue
            if len(ra) == 1:
                for i in range(len(rb) if closed else len(rb) - 1):
                    bm.faces.new((ra[0], rb[(i + 1) % len(rb)], rb[i]))
            elif len(rb) == 1:
                for i in range(len(ra) if closed else len(ra) - 1):
                    bm.faces.new((ra[i], ra[(i + 1) % len(ra)], rb[0]))
            else:
                for i in range(len(ra) if closed else len(ra) - 1):
                    k = (i + 1) % len(ra)
                    bm.faces.new((ra[i], ra[k], rb[k], rb[i]))
        if cap and closed:
            if len(rings[0]) > 2:
                bm.faces.new(list(reversed(rings[0])))
            if len(rings[-1]) > 2:
                bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def plate(self, outline, depth, at=None, bevel=0.03, segments=1):
        """Flat shape: outline [(x, y)] in the XY plane, extruded `depth` along Z
        (centred), every edge bevelled."""
        bm = bmesh.new()
        verts = [bm.verts.new((x, y, -depth / 2)) for x, y in outline]
        face = bm.faces.new(verts)
        bm.normal_update()
        if face.normal.z > 0:
            face.normal_flip()
        ext = bmesh.ops.extrude_face_region(bm, geom=[face])
        moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0, 0, depth), verts=moved)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        _bevel_all(bm, min(bevel, depth * 0.45), segments)
        return self._add(bm, at)

    def blade(self, spine, width, thick, at=None, single=False, back=0.0, samples=24, tip=True):
        """Lofted blade along a 2D spine in the XY plane.

        spine(t) -> (x, y) for t 0..1 (t = 0 at the guard).
        width(t) -> edge distance from the spine, on the spine's LEFT normal
                    (for a double-edged blade the right side mirrors it).
        thick(t) -> half thickness at the ridge.
        single:  single-edged; `back(t)` (or a float) is the blunt back's
                 width on the right side.
        """
        pts = [Vector((*spine(i / samples), 0)) for i in range(samples + 1)]
        bm = bmesh.new()
        rings = []
        last = samples if tip else samples + 1
        for i in range(last):
            t = i / samples
            p = pts[i]
            a = pts[max(i - 1, 0)]
            b = pts[min(i + 1, samples)]
            tan = (b - a).normalized()
            n = Vector((-tan.y, tan.x, 0))
            w, th = width(t), thick(t)
            if single:
                bw = back(t) if callable(back) else back
                ring = [p + n * w, p + n * w * 0.35 + Vector((0, 0, -th)), p - n * bw + Vector((0, 0, -th * 0.8)),
                        p - n * bw + Vector((0, 0, th * 0.8)), p + n * w * 0.35 + Vector((0, 0, th))]
            else:
                ring = [p + n * w, p + n * w * 0.45 + Vector((0, 0, -th * 0.55)), p + Vector((0, 0, -th)),
                        p - n * w * 0.45 + Vector((0, 0, -th * 0.55)), p - n * w,
                        p - n * w * 0.45 + Vector((0, 0, th * 0.55)), p + Vector((0, 0, th)),
                        p + n * w * 0.45 + Vector((0, 0, th * 0.55))]
            rings.append([bm.verts.new(v) for v in ring])
        for ra, rb in zip(rings, rings[1:]):
            m = len(ra)
            for j in range(m):
                k = (j + 1) % m
                bm.faces.new((ra[j], ra[k], rb[k], rb[j]))
        bm.faces.new(list(reversed(rings[0])))
        if tip:
            tv = bm.verts.new(pts[-1])
            r = rings[-1]
            for j in range(len(r)):
                bm.faces.new((r[j], r[(j + 1) % len(r)], tv))
        else:
            bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def sweep(self, path, radius, at=None, sides=6, closed=False, radii=None):
        """A tube through 3D points (studs). radii: optional per-point radius."""
        pts = [Vector(p) for p in path]
        n = len(pts)
        bm = bmesh.new()
        rings = []
        prev_side = None
        for i, p in enumerate(pts):
            if closed:
                a, b = pts[(i - 1) % n], pts[(i + 1) % n]
            else:
                a, b = pts[max(i - 1, 0)], pts[min(i + 1, n - 1)]
            tan = (b - a).normalized()
            ref = prev_side if prev_side is not None else (Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0)))
            side = tan.cross(ref).cross(tan)
            if side.length < 1e-6:
                side = tan.orthogonal()
            side.normalize()
            prev_side = side
            up = tan.cross(side)
            r = radii[i] if radii else radius
            rings.append([bm.verts.new(p + side * math.cos(2 * math.pi * j / sides) * r
                                       + up * math.sin(2 * math.pi * j / sides) * r) for j in range(sides)])
        segs = n if closed else n - 1
        for i in range(segs):
            ra, rb = rings[i], rings[(i + 1) % n]
            for j in range(sides):
                k = (j + 1) % sides
                bm.faces.new((ra[j], ra[k], rb[k], rb[j]))
        if not closed:
            bm.faces.new(list(reversed(rings[0])))
            bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def loft(self, rings, at=None, cap=(True, True), thickness=0.0, loop=False):
        """Join rings of points (each the same count, closed loops). With
        thickness, the surface is a shell solidified inward. loop=True also
        joins the last ring back to the first (a closed tube of rings, e.g. a
        collar's cross-section swept around the neck)."""
        bm = bmesh.new()
        vr = [[bm.verts.new(p) for p in ring] for ring in rings]
        m = len(vr[0])
        pairs = list(zip(vr, vr[1:])) + ([(vr[-1], vr[0])] if loop else [])
        if loop:
            cap = (False, False)
        for ra, rb in pairs:
            for j in range(m):
                k = (j + 1) % m
                bm.faces.new((ra[j], ra[k], rb[k], rb[j]))
        if cap[0]:
            bm.faces.new(list(reversed(vr[0])))
        if cap[1]:
            bm.faces.new(vr[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if thickness:
            bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=thickness)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def loft_open(self, rows, at=None, thickness=0.0):
        """A sheet through rows of points (each the same count, NOT closed):
        capes, sleeves, drapes. thickness solidifies it inward."""
        bm = bmesh.new()
        vr = [[bm.verts.new(p) for p in row] for row in rows]
        for ra, rb in zip(vr, vr[1:]):
            for j in range(len(ra) - 1):
                bm.faces.new((ra[j], ra[j + 1], rb[j + 1], rb[j]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if thickness:
            bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=thickness)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def shell(self, outline, depth, bend_x=0.0, bend_y=0.0, at=None, cuts=8, bevel=0.03):
        """A plate curved like a shield or armour plate: convex toward the
        front (-Z). bend_x / bend_y are the radii of curvature across X / Y
        (0 = flat)."""
        bm = bmesh.new()
        verts = [bm.verts.new((x, y, -depth / 2)) for x, y in outline]
        face = bm.faces.new(verts)
        bm.normal_update()
        if face.normal.z > 0:
            face.normal_flip()
        ext = bmesh.ops.extrude_face_region(bm, geom=[face])
        moved = [g for g in ext["geom"] if isinstance(g, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, vec=(0, 0, depth), verts=moved)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        xs = [p[0] for p in outline]
        ys = [p[1] for p in outline]
        for axis, lo, hi in ((0, min(xs), max(xs)), (1, min(ys), max(ys))):
            for i in range(1, cuts):
                co = [0, 0, 0]
                co[axis] = lerp(lo, hi, i / cuts)
                no = [0, 0, 0]
                no[axis] = 1
                geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
                bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no)
        _bevel_sharp(bm, min(bevel, depth * 0.45), 50)
        for v in bm.verts:
            v.co = bend(v.co, bend_x, bend_y)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return self._add(bm, at)

    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


def bend(co, bend_x=0.0, bend_y=0.0):
    """Curve a point so a flat plate becomes convex toward -Z."""
    x, y, z = co
    if bend_x:
        z += x * x / (2 * bend_x)
    if bend_y:
        z += y * y / (2 * bend_y)
    return Vector((x, y, z))


def outline_offset(outline, d):
    """Offset a closed 2D outline outward by d (simple miter, convex-ish shapes)."""
    n = len(outline)
    out = []
    area = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
    sign = 1 if area > 0 else -1
    for i in range(n):
        p0, p1, p2 = Vector(outline[i - 1]), Vector(outline[i]), Vector(outline[(i + 1) % n])
        e1 = (p1 - p0).normalized()
        e2 = (p2 - p1).normalized()
        n1 = Vector((e1.y, -e1.x)) * sign
        n2 = Vector((e2.y, -e2.x)) * sign
        m = (n1 + n2)
        if m.length < 1e-6:
            m = n1
        m.normalize()
        k = max(m.dot(n1), 0.3)
        q = p1 + m * (d / k)
        out.append((q.x, q.y))
    return out


def circle(r, n=24, cx=0.0, cy=0.0, start=0.0, sx=1.0):
    return [(cx + r * sx * math.cos(start + 2 * math.pi * i / n), cy + r * math.sin(start + 2 * math.pi * i / n))
            for i in range(n)]


def arc_pts(cx, cy, r, a0, a1, n):
    return [(cx + r * math.cos(math.radians(lerp(a0, a1, i / (n - 1)))),
             cy + r * math.sin(math.radians(lerp(a0, a1, i / (n - 1))))) for i in range(n)]


def mirror_x(half):
    """Close a right-half outline (top to bottom, x >= 0) into a full symmetric outline."""
    right = list(half)
    left = [(-x, y) for x, y in reversed(half) if abs(x) > 1e-6]
    return right + left


def ellipse_ring(cx, y, rx, rz, n=24, front_push=None):
    """Ring of points around Y at height y (armour bodies). front_push(a)
    adds extra radius by angle a (a = -90 deg is the front, -Z)."""
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n - math.pi / 2
        k = 1 + (front_push(a) if front_push else 0)
        pts.append(Vector((cx + rx * k * math.cos(a), y, rz * k * math.sin(a))))
    return pts


def square_ring(cx, y, half, n=24, p=4.0, cz=0.0, half_z=None):
    """A rounded square ring around Y (a superellipse): fits a blocky R15 arm or torso."""
    hz = half if half_z is None else half_z
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n - math.pi / 2
        c, s_ = math.cos(a), math.sin(a)
        r = 1 / (abs(c) ** p + abs(s_) ** p) ** (1 / p)
        out.append(Vector((cx + half * r * c, y, cz + hz * r * s_)))
    return out


def spine_frame(spine, t, eps=1e-3):
    """Point and left normal of a 2D spine at t."""
    a = Vector(spine(max(t - eps, 0)))
    b = Vector(spine(min(t + eps, 1)))
    p = Vector(spine(t))
    tan = (b - a).normalized()
    return p, Vector((-tan.y, tan.x))


def inlay(part, spine, width, thick, t0, t1, frac=0.0, w=0.03, lift=0.012, samples=16):
    """A thin glowing line along a blade's ridge (both faces), from t0 to t1.
    frac moves it toward the edge (0 = on the spine, 0.35 = a single-edged
    blade's ridge line)."""
    def sp(u):
        t = lerp(t0, t1, u)
        p, n = spine_frame(spine, t)
        q = p + n * width(t) * frac
        return (q.x, q.y)

    def wd(u):
        return w * min(1.0, 4 * u, 4 * (1 - u)) + 0.004

    def th(u):
        return thick(lerp(t0, t1, u)) + lift
    return part.blade(sp, wd, th, samples=samples, tip=True)


def orient(x, y, z, *turns, s=1.0):
    """Translation, then rotations applied to the part in the order given:
    orient(0, 3, 0, ("X", 90), ("Y", -90)) first tips the part forward 90
    degrees about X, then turns it about Y. Angles in degrees."""
    m = Matrix.Scale(s, 4)
    for axis, d in turns:
        m = Matrix.Rotation(math.radians(d), 4, axis) @ m
    return Matrix.Translation((x, y, z)) @ m
