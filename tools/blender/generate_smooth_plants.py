"""No Man's Sky 方向的平滑植被资产生成器（Blender 5.x）。

用法：
  blender --background --factory-startup --python tools/blender/generate_smooth_plants.py -- --out assets/vegetation

和旧的 generate_voxel_plants.py 保持相同的 GLB 文件名/根节点约定，但改用
低面数、平滑着色的有机网格：弯曲的树干、圆润的叶团、双面草叶、星形花瓣。
顶点色仍在 COLOR_0；茶色/树干 alpha=0，叶子/花瓣 alpha=1。
"""
import bpy
import math
import random
import sys
from mathutils import Vector

TAU = math.tau


# ---------------------------------------------------------------------------
# palettes (sRGB -> linear)
# ---------------------------------------------------------------------------

def _srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def C(hex_color: str, alpha: float = 1.0):
    h = hex_color.lstrip("#")
    vals = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    r, g, b = (_srgb_to_linear(v) for v in vals)
    return (r, g, b, alpha)


OAK_GREEN = [
    C("#4fba57"), C("#68cd68"), C("#3fa66a"), C("#85dc78"), C("#30945a"),
]
OAK_GOLD = [
    C("#d99937"), C("#eab548"), C("#bd7f2f"), C("#f7cf6a"), C("#a66a29"),
]
TALL_TEAL = [
    C("#2aa89a"), C("#3bc6b2"), C("#1f8d8b"), C("#63dfc6"), C("#1c777e"),
]
PINE_BLUE = [
    C("#1e8298"), C("#2ca6b2"), C("#39c1c3"), C("#196d88"), C("#55d4cc"),
]
PINE_VIOLET = [
    C("#8052bd"), C("#a06bd8"), C("#6b3fa8"), C("#bb86e6"), C("#5a3298"),
]
BUSH_MAGENTA = [
    C("#b947ad"), C("#d95ec7"), C("#9a3a9d"), C("#ed82db"), C("#81318b"),
]
BUSH_TEAL = [
    C("#2db29c"), C("#49d3b6"), C("#248f87"), C("#78e4ca"), C("#1d777c"),
]
GRASS_PALETTE = [
    C("#3e9e3e"), C("#56b64a"), C("#2d8751"), C("#69c15a"), C("#247447"),
]
TRUNK = [
    C("#3a2d27", 0.0), C("#4a3830", 0.0), C("#5b4639", 0.0),
    C("#6a5444", 0.0), C("#30241f", 0.0),
]
ROCK = [
    C("#444c58", 0.0), C("#56606d", 0.0), C("#697480", 0.0),
    C("#7c8792", 0.0), C("#3a414b", 0.0),
]
STEM = C("#2e6b3a", 0.0)
PETAL = C("#f4efe0", 1.0)
CENTER = C("#ffd368", 0.0)


# ---------------------------------------------------------------------------
# mesh builder
# ---------------------------------------------------------------------------

class MeshBuilder:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.colors = []

    def add_vertex(self, p, c):
        self.verts.append((float(p[0]), float(p[1]), float(p[2])))
        self.colors.append(c)
        return len(self.verts) - 1

    def oriented_face(self, indices, center):
        if len(indices) < 3:
            return
        p0 = Vector(self.verts[indices[0]])
        p1 = Vector(self.verts[indices[1]])
        p2 = Vector(self.verts[indices[2]])
        n = (p1 - p0).cross(p2 - p0)
        if n.length_squared < 1e-12:
            return
        mid = (p0 + p1 + p2) / 3.0
        if n.dot(mid - center) < 0.0:
            indices = list(reversed(indices))
        self.faces.append(tuple(indices))

    @staticmethod
    def _shade(base, scale):
        return (
            min(float(base[0]) * scale, 1.0),
            min(float(base[1]) * scale, 1.0),
            min(float(base[2]) * scale, 1.0),
            float(base[3]),
        )

    def ellipsoid(self, center, radii, palette, rng, alpha=1.0,
                  segments=12, rings=5, yaw=0.0, jitter=0.0, color_scale=1.0,
                  base_color=None, top_light=0.16):
        c = Vector(center)
        rx, ry, rz = radii
        base = base_color if base_color is not None else palette[rng.randrange(len(palette))]
        cy = math.cos(yaw)
        sy = math.sin(yaw)

        def make_color(zfrac):
            scale = color_scale * (0.86 + top_light * zfrac) * rng.uniform(0.94, 1.07)
            return self._shade(base, scale)

        def point(phi, theta):
            s = math.sin(phi)
            x = s * math.cos(theta) * rx
            y = s * math.sin(theta) * ry
            z = math.cos(phi) * rz
            if jitter > 0.0:
                k = 1.0 + jitter * rng.uniform(-1.0, 1.0)
                x *= k
                y *= k
                z *= k
            xr = x * cy - y * sy
            yr = x * sy + y * cy
            return Vector((center[0] + xr, center[1] + yr, center[2] + z))

        top = self.add_vertex((center[0], center[1], center[2] + rz), make_color(1.0))
        ring_ids = []
        for i in range(1, rings):
            phi = math.pi * i / rings
            zfrac = 1.0 - i / float(rings)
            ring = []
            for j in range(segments):
                theta = TAU * j / segments
                ring.append(self.add_vertex(point(phi, theta), make_color(zfrac)))
            ring_ids.append(ring)
        bottom = self.add_vertex((center[0], center[1], center[2] - rz), make_color(0.0))

        if not ring_ids:
            return
        for j in range(segments):
            self.oriented_face((top, ring_ids[0][j], ring_ids[0][(j + 1) % segments]), c)
        for i in range(len(ring_ids) - 1):
            a = ring_ids[i]
            b = ring_ids[i + 1]
            for j in range(segments):
                j2 = (j + 1) % segments
                self.oriented_face((a[j], a[j2], b[j2], b[j]), c)
        last = ring_ids[-1]
        for j in range(segments):
            self.oriented_face((bottom, last[(j + 1) % segments], last[j]), c)

    def tube(self, points, radii, palette, rng, sides=8, alpha=0.0,
             base_color=None):
        base = base_color if base_color is not None else palette[rng.randrange(len(palette))]
        centers = [Vector(p) for p in points]
        rings = []
        for i, p in enumerate(centers):
            r = radii[i]
            col = self._shade(base, 0.90 + 0.16 * (i / max(len(centers) - 1, 1)))
            ring = []
            for j in range(sides):
                a = TAU * j / sides
                ring.append(self.add_vertex((p.x + math.cos(a) * r, p.y + math.sin(a) * r, p.z), col))
            rings.append(ring)
        for i in range(len(rings) - 1):
            a = rings[i]
            b = rings[i + 1]
            mid = (centers[i] + centers[i + 1]) * 0.5
            for j in range(sides):
                j2 = (j + 1) % sides
                self.oriented_face((a[j], a[j2], b[j2], b[j]), mid)
        # caps (树根会埋进地面，顶部盖住即可)
        col = self._shade(base, 0.95)
        cb = self.add_vertex(centers[0], col)
        ct = self.add_vertex(centers[-1], col)
        for j in range(sides):
            j2 = (j + 1) % sides
            self.oriented_face((cb, rings[0][j2], rings[0][j]), centers[0])
            self.oriented_face((ct, rings[-1][j], rings[-1][j2]), centers[-1])

    def blade(self, base, yaw, height, width, lean, palette, rng, alpha=1.0,
              segments=4):
        base_color = palette[rng.randrange(len(palette))]
        side = Vector((-math.sin(yaw), math.cos(yaw), 0.0))
        forward = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        rows = []
        for i in range(segments + 1):
            t = i / float(segments)
            center = Vector(base) + Vector((0.0, 0.0, height * t)) + forward * (lean * t * t)
            w = width * (1.0 - 0.72 * t)
            col = self._shade(base_color, 0.88 + 0.20 * t)
            l = self.add_vertex(center - side * (w * 0.5), col)
            r = self.add_vertex(center + side * (w * 0.5), col)
            rows.append((l, r))
        for i in range(segments):
            a = rows[i]
            b = rows[i + 1]
            self.faces.append((a[0], a[1], b[1], b[0]))

    def faces_count(self):
        return len(self.faces)


# ---------------------------------------------------------------------------
# plants
# ---------------------------------------------------------------------------

def build_oak(seed, variant=0, tall=False, far=False):
    rng = random.Random(seed + variant * 7919)
    mb = MeshBuilder()
    palette = [OAK_GREEN, OAK_GOLD, TALL_TEAL][variant % 3]
    trunk_h = 7.8 if tall else 5.6
    base_r = 0.48 if tall else 0.56
    points = [
        Vector((0.0, 0.0, -0.55)),
        Vector((0.05, 0.0, 0.9)),
        Vector((rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18), trunk_h * 0.56)),
        Vector((rng.uniform(-0.30, 0.30), rng.uniform(-0.30, 0.30), trunk_h)),
    ]
    mb.tube(points, [base_r * 1.55, base_r, base_r * 0.82, base_r * 0.55],
            TRUNK, rng, sides=5 if far else 9,
            base_color=TRUNK[rng.randrange(len(TRUNK))])

    canopy_z = 9.4 if tall else 6.9
    spread = 2.3 if tall else 2.9
    cluster_r = 1.65 if tall else 2.0
    clusters = [(Vector((0.0, 0.0, canopy_z + 0.5)), Vector((2.2, 2.2, 1.55)))]
    count = 3 if far else (6 if tall else 7)
    for i in range(count):
        ang = TAU * i / count + rng.uniform(-0.28, 0.28)
        rad = rng.uniform(spread * 0.45, spread)
        c = Vector((math.cos(ang) * rad, math.sin(ang) * rad, canopy_z + rng.uniform(-0.9, 1.2)))
        rr = cluster_r * rng.uniform(0.78, 1.08)
        clusters.append((c, Vector((rr, rr, rr * rng.uniform(0.72, 0.95)))))
        if not far:
            mb.tube([Vector((0.0, 0.0, trunk_h - 0.8)), c],
                    [0.13, 0.06], TRUNK, rng, sides=6,
                    base_color=TRUNK[rng.randrange(len(TRUNK))])
    for c, r in clusters:
        mb.ellipsoid(c, r, palette, rng, alpha=1.0,
                     segments=6 if far else 12, rings=3 if far else 5,
                     color_scale=1.04)
    return mb


def build_pine(seed, variant=0, far=False):
    rng = random.Random(seed + variant * 104729)
    mb = MeshBuilder()
    palette = PINE_VIOLET if variant % 2 else PINE_BLUE
    trunk_h = 10.8
    mb.tube([
        Vector((0.0, 0.0, -0.55)),
        Vector((0.04, 0.0, 0.9)),
        Vector((0.0, 0.0, trunk_h * 0.55)),
        Vector((0.0, 0.0, trunk_h)),
    ], [0.72, 0.54, 0.36, 0.20], TRUNK, rng, sides=5 if far else 9,
        base_color=TRUNK[rng.randrange(len(TRUNK))])
    tiers = 3 if far else 6
    for i in range(tiers):
        t = i / float(tiers - 1)
        z = 3.1 + t * 6.6
        radius = 3.0 * (1.0 - t) + 0.55
        mb.ellipsoid(Vector((0.0, 0.0, z)), Vector((radius, radius, 0.92 + 0.18 * (1.0 - t))),
                     palette, rng, alpha=1.0,
                     segments=7 if far else 14, rings=3 if far else 4,
                     color_scale=1.04)
    mb.ellipsoid(Vector((0.0, 0.0, 10.35)), Vector((0.75, 0.75, 1.0)),
                 palette, rng, alpha=1.0,
                 segments=5 if far else 10, rings=3 if far else 4)
    return mb


def build_bush(seed, variant=0):
    rng = random.Random(seed + variant * 65537)
    mb = MeshBuilder()
    palette = BUSH_TEAL if variant % 2 else BUSH_MAGENTA
    mb.tube([Vector((0.0, 0.0, -0.45)), Vector((0.0, 0.0, 0.55)),
             Vector((0.05, 0.0, 0.95))], [0.28, 0.20, 0.11], TRUNK, rng,
            sides=7, base_color=TRUNK[rng.randrange(len(TRUNK))])
    for i in range(4):
        ang = TAU * i / 4 + rng.uniform(-0.3, 0.3)
        rad = rng.uniform(0.2, 0.9) if i else 0.0
        c = Vector((math.cos(ang) * rad, math.sin(ang) * rad, 1.15 + rng.uniform(-0.15, 0.35)))
        r = rng.uniform(0.95, 1.35)
        mb.ellipsoid(c, Vector((r, r, r * 0.8)), palette, rng, alpha=1.0,
                     segments=11, rings=4, color_scale=1.04)
    return mb


def build_rock(seed, variant=0):
    rng = random.Random(seed + variant * 31337)
    mb = MeshBuilder()
    mb.ellipsoid(Vector((0.0, 0.0, 0.35)), Vector((1.45, 1.15, 0.95)), ROCK, rng,
                 alpha=0.0, segments=12, rings=5, jitter=0.24)
    mb.ellipsoid(Vector((rng.uniform(-0.8, 0.8), rng.uniform(-0.5, 0.5), 0.25)),
                 Vector((0.8, 0.85, 0.65)), ROCK, rng, alpha=0.0,
                 segments=10, rings=4, jitter=0.22)
    return mb


def build_grass(seed=11):
    rng = random.Random(seed)
    mb = MeshBuilder()
    for i in range(7):
        ang = TAU * i / 7 + rng.uniform(-0.35, 0.35)
        rad = rng.uniform(0.0, 0.18)
        base = Vector((math.cos(ang) * rad, math.sin(ang) * rad, 0.0))
        mb.blade(base, ang + rng.uniform(-0.7, 0.7), rng.uniform(0.42, 0.92),
                 rng.uniform(0.075, 0.15), rng.uniform(0.10, 0.34),
                 GRASS_PALETTE, rng, alpha=1.0, segments=4)
    return mb


def build_flower(seed=13):
    rng = random.Random(seed)
    mb = MeshBuilder()
    mb.tube([Vector((0.0, 0.0, -0.05)), Vector((0.0, 0.02, 0.25)),
             Vector((0.03, 0.0, 0.47))], [0.032, 0.024, 0.018], [STEM], rng,
            sides=6, base_color=STEM)
    for i in range(6):
        yaw = TAU * i / 6
        c = Vector((math.cos(yaw) * 0.15, math.sin(yaw) * 0.15, 0.55))
        mb.ellipsoid(c, Vector((0.22, 0.065, 0.045)), [PETAL], rng,
                     alpha=1.0, segments=9, rings=3, yaw=yaw, color_scale=1.0,
                     base_color=PETAL)
    mb.ellipsoid(Vector((0.0, 0.0, 0.56)), Vector((0.075, 0.075, 0.065)),
                 [CENTER], rng, alpha=0.0, segments=8, rings=3,
                 base_color=CENTER)
    return mb


# ---------------------------------------------------------------------------
# blender export
# ---------------------------------------------------------------------------

def make_mesh_object(verts, faces, colors, name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update(calc_edges=True)
    attr = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    flat = []
    for loop in mesh.loops:
        c = colors[loop.vertex_index]
        flat.extend((float(c[0]), float(c[1]), float(c[2]), float(c[3])))
    attr.data.foreach_set("color", flat)
    try:
        mesh.color_attributes.active_color = attr
    except Exception:
        pass
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)


def export_asset(name, mb, out_dir):
    obj = make_mesh_object(mb.verts, mb.faces, mb.colors, name)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    path = f"{out_dir}/{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_active_vertex_color_when_no_material=True,
        export_materials="NONE",
        export_texcoords=False,
        export_normals=True,
        export_yup=True,
    )
    print(f"[smooth_plants] exported {name}.glb verts={len(mb.verts)} faces={len(mb.faces)}")
    bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)


def main():
    args = sys.argv
    out_dir = "assets/vegetation"
    if "--" in args:
        user = args[args.index("--") + 1:]
        if "--out" in user:
            out_dir = user[user.index("--out") + 1]
    import os
    os.makedirs(out_dir, exist_ok=True)
    clear_scene()
    builders = [
        ("tree_oak_a", lambda: build_oak(101, 0)),
        ("tree_oak_b", lambda: build_oak(202, 1)),
        ("tree_oak_tall_a", lambda: build_oak(303, 2, tall=True)),
        ("tree_pine_a", lambda: build_pine(404, 0)),
        ("tree_pine_b", lambda: build_pine(505, 1)),
        ("bush_a", lambda: build_bush(606, 0)),
        ("bush_b", lambda: build_bush(707, 1)),
        ("rock_a", lambda: build_rock(808, 0)),
        ("rock_b", lambda: build_rock(909, 1)),
    ]
    for name, fn in builders:
        export_asset(name, fn(), out_dir)
    for name, fn in [
        ("tree_oak_a_far", lambda: build_oak(101, 0, far=True)),
        ("tree_oak_b_far", lambda: build_oak(202, 1, far=True)),
        ("tree_oak_tall_a_far", lambda: build_oak(303, 2, tall=True, far=True)),
        ("tree_pine_a_far", lambda: build_pine(404, 0, far=True)),
        ("tree_pine_b_far", lambda: build_pine(505, 1, far=True)),
    ]:
        export_asset(name, fn(), out_dir)
    export_asset("grass_tuft", build_grass(11), out_dir)
    export_asset("flower", build_flower(13), out_dir)
    print("[smooth_plants] done")


# ---------------------------------------------------------------------------
# NMS v2: umbrella / fan / palm / tiered silhouettes
# ---------------------------------------------------------------------------

def _lobe(mb, yaw, center_r, z, length, width, thick, palette, rng,
          far=False, puff=False, seg=None, rings=None, jitter=0.07):
    c = Vector((math.cos(yaw) * center_r, math.sin(yaw) * center_r, z))
    mb.ellipsoid(c, Vector((length, width, thick)), palette, rng,
                 alpha=1.0,
                 segments=(5 if far else 9) if seg is None else seg,
                 rings=(2 if far else 3) if rings is None else rings,
                 yaw=yaw, jitter=jitter, color_scale=1.04)
    if puff and not far:
        d = Vector((math.cos(yaw), math.sin(yaw), 0.0))
        pc = c + d * (length * 0.68) + Vector((0.0, 0.0, -0.05))
        mb.ellipsoid(pc, Vector((length * 0.38, width * 0.90, thick * 1.55)),
                     palette, rng, alpha=1.0, segments=7, rings=2,
                     yaw=yaw, jitter=0.10, color_scale=1.07)


def _umbrella_tree(seed, variant=0, tall=False, gold=False, far=False):
    rng = random.Random(seed + variant * 7919)
    mb = MeshBuilder()
    palette = TALL_TEAL if tall else (OAK_GOLD if gold else OAK_GREEN)
    trunk_h = 8.7 if tall else 5.4
    base_r = 0.58 if tall else 0.62
    lean_x = rng.uniform(-0.55, 0.55)
    lean_y = rng.uniform(-0.55, 0.55)
    points = [
        Vector((0.0, 0.0, -0.55)),
        Vector((0.04, 0.0, 0.8)),
        Vector((lean_x * 0.25, lean_y * 0.25, trunk_h * 0.50)),
        Vector((lean_x * 0.75, lean_y * 0.75, trunk_h * 0.84)),
        Vector((lean_x, lean_y, trunk_h + 0.35)),
    ]
    mb.tube(points, [base_r * 1.65, base_r, base_r * 0.80, base_r * 0.55, base_r * 0.32],
            TRUNK, rng, sides=5 if far else 8,
            base_color=TRUNK[rng.randrange(len(TRUNK))])
    top_z = trunk_h + 0.3
    if tall:
        tiers = [
            (top_z - 2.55, 6, 1.15, 1.85, 0.50, 0.18),
            (top_z - 1.25, 5, 1.00, 1.62, 0.46, 0.17),
            (top_z - 0.05, 4, 0.86, 1.38, 0.42, 0.16),
        ]
        if far:
            tiers = [(top_z - 2.4, 4, 1.05, 1.80, 0.50, 0.18),
                     (top_z - 0.9, 3, 0.9, 1.55, 0.46, 0.17)]
    elif gold:
        tiers = [(top_z + 0.2, 7, 1.1, 2.05, 0.54, 0.19),
                 (top_z - 0.95, 5, 1.0, 1.70, 0.50, 0.18)]
        if far:
            tiers = [(top_z + 0.1, 5, 1.1, 2.0, 0.52, 0.18),
                     (top_z - 0.9, 3, 1.0, 1.65, 0.48, 0.17)]
    else:
        tiers = [(top_z + 0.15, 8, 1.15, 1.98, 0.56, 0.20),
                 (top_z - 0.95, 5, 1.02, 1.62, 0.50, 0.18)]
        if far:
            tiers = [(top_z + 0.1, 5, 1.1, 2.0, 0.55, 0.20),
                     (top_z - 0.85, 3, 1.0, 1.65, 0.50, 0.18)]
    for tier_i, (tz, count, radial, length, width, thick) in enumerate(tiers):
        for i in range(count):
            yaw = TAU * i / count + rng.uniform(-0.22, 0.22) + tier_i * 0.31
            rr = radial * rng.uniform(0.82, 1.12)
            ll = length * rng.uniform(0.84, 1.14)
            z = tz + rng.uniform(-0.14, 0.14) - 0.16 * (ll / max(length, 0.01))
            _lobe(mb, yaw, rr, z, ll, width * rng.uniform(0.9, 1.1),
                  thick * rng.uniform(0.88, 1.15), palette, rng, far=far,
                  puff=(i % 2 == 0 or tier_i == 0), jitter=0.085)
            if not far:
                # raised radial rib/underside leaves the silhouette less like a plain blob
                rib_z = z - 0.13
                mb.ellipsoid(Vector((math.cos(yaw) * (rr + ll * 0.25), math.sin(yaw) * (rr + ll * 0.25), rib_z)),
                             Vector((ll * 0.72, width * 0.30, thick * 0.72)),
                             palette, rng, alpha=1.0, segments=6, rings=2,
                             yaw=yaw, jitter=0.06, color_scale=0.88)
            if not far and i < 3:
                start = Vector((lean_x * 0.70, lean_y * 0.70, trunk_h * 0.75 - tier_i * 0.55))
                end = Vector((math.cos(yaw) * rr * 0.72, math.sin(yaw) * rr * 0.72,
                              tz - 0.12))
                mb.tube([start, end], [0.13 if i == 0 else 0.09, 0.045], TRUNK, rng,
                        sides=6, base_color=TRUNK[rng.randrange(len(TRUNK))])
    # central crown bulb
    mb.ellipsoid(Vector((lean_x, lean_y, top_z + 0.18)), Vector((0.78, 0.78, 0.62)),
                 palette, rng, alpha=1.0,
                 segments=7 if far else 10, rings=2 if far else 3, jitter=0.08)
    return mb


def build_oak(seed, variant=0, tall=False, far=False):
    if tall:
        return _umbrella_tree(seed, variant, tall=True, far=far)
    return _umbrella_tree(seed, variant, tall=False, gold=(variant % 2 == 1), far=far)


def _palm_tree(seed, variant=0, far=False):
    rng = random.Random(seed + variant * 104729)
    mb = MeshBuilder()
    palette = PINE_BLUE
    trunk_h = 8.6
    lean_x = rng.uniform(-0.35, 0.35)
    lean_y = rng.uniform(-0.35, 0.35)
    points = [Vector((0.0, 0.0, -0.55)), Vector((0.04, 0.0, 0.8)),
              Vector((lean_x * 0.4, lean_y * 0.4, trunk_h * 0.55)),
              Vector((lean_x, lean_y, trunk_h))]
    mb.tube(points, [0.82, 0.58, 0.37, 0.22], TRUNK, rng,
            sides=5 if far else 8, base_color=TRUNK[rng.randrange(len(TRUNK))])
    crown_z = trunk_h - 0.05
    layers = [(crown_z, 8 if not far else 4, 2.35, 0.17, 0.0),
              (crown_z - 0.65, 4 if not far else 2, 1.75, 0.22, 0.45)]
    for layer_i, (lz, count, length, droop, phase) in enumerate(layers):
        for i in range(count):
            yaw = TAU * i / count + rng.uniform(-0.18, 0.18) + phase
            segs = 2 if far else 3
            for j in range(segs):
                t = (j + 0.5) / segs
                radial = 0.30 + t * (length * 1.25)
                z = lz - droop * (t + 0.15) - 0.26 * t * t
                ll = length * (0.62 if j == 0 else (0.50 if j == 1 else 0.34))
                _lobe(mb, yaw, radial, z, ll, 0.37 if j == 0 else 0.31,
                      0.17 if j == 0 else 0.13, palette, rng, far=far,
                      seg=5 if far else 7, rings=2 if far else 3,
                      jitter=0.075)
            if not far:
                tip = Vector((math.cos(yaw) * (length * 1.45), math.sin(yaw) * (length * 1.45),
                              lz - droop * 1.25 - 0.32))
                mb.ellipsoid(tip, Vector((0.52, 0.34, 0.15)), palette, rng,
                             alpha=1.0, segments=7, rings=2, yaw=yaw,
                             jitter=0.10, color_scale=1.06)
    mb.ellipsoid(Vector((lean_x, lean_y, crown_z + 0.15)), Vector((0.42, 0.42, 0.55)),
                 palette, rng, alpha=1.0, segments=6 if far else 8,
                 rings=2 if far else 3, jitter=0.06)
    return mb


def _tier_tree(seed, variant=1, far=False):
    rng = random.Random(seed + variant * 9341)
    mb = MeshBuilder()
    palette = PINE_VIOLET
    trunk_h = 10.6
    mb.tube([Vector((0.0, 0.0, -0.55)), Vector((0.04, 0.0, 0.9)),
             Vector((0.0, 0.0, trunk_h * 0.55)), Vector((0.0, 0.0, trunk_h))],
            [0.74, 0.56, 0.37, 0.18], TRUNK, rng,
            sides=5 if far else 8, base_color=TRUNK[rng.randrange(len(TRUNK))])
    tiers = 3 if far else 4
    count = 4 if far else 7
    for ti in range(tiers):
        t = ti / float(tiers - 1)
        tz = 3.0 + t * 6.6
        length = (2.15 - 1.28 * t) if far else (2.25 - 1.28 * t)
        for i in range(count):
            yaw = TAU * i / count + rng.uniform(-0.2, 0.2) + ti * 0.42
            radial = (0.50 + 0.10 * ti) * rng.uniform(0.85, 1.1)
            z = tz - 0.30 - rng.uniform(0.0, 0.18)
            _lobe(mb, yaw, radial, z, length, 0.44 if not far else 0.5,
                  0.19 if not far else 0.22, palette, rng, far=far,
                  puff=(not far and i % 2 == 0), seg=5 if far else 8,
                  rings=2 if far else 3, jitter=0.08)
            if not far and i % 3 == 0:
                mb.ellipsoid(Vector((math.cos(yaw) * (radial + length * 0.55),
                                     math.sin(yaw) * (radial + length * 0.55), z + 0.10)),
                             Vector((length * 0.42, 0.32, 0.20)), palette, rng,
                             alpha=1.0, segments=7, rings=2, yaw=yaw,
                             jitter=0.10, color_scale=1.08)
    mb.ellipsoid(Vector((0.0, 0.0, 10.2)), Vector((0.56, 0.56, 0.72)),
                 palette, rng, alpha=1.0, segments=6 if far else 8,
                 rings=2 if far else 3, jitter=0.07)
    return mb


def build_pine(seed, variant=0, far=False):
    if variant % 2 == 0:
        return _palm_tree(seed, variant, far=far)
    return _tier_tree(seed, variant, far=far)


def _thin_blade(mb, base, yaw, height, width, lean, curve, palette, rng,
                alpha=1.0, segments=5):
    base_color = palette[rng.randrange(len(palette))]
    side = Vector((-math.sin(yaw), math.cos(yaw), 0.0))
    forward = Vector((math.cos(yaw), math.sin(yaw), 0.0))
    rows = []
    for i in range(segments):
        t = i / float(segments)
        center = (Vector(base) + Vector((0.0, 0.0, height * t))
                  + forward * (lean * t * t)
                  + side * (curve * math.sin(math.pi * t)))
        w = width * ((1.0 - t) ** 0.78)
        col = mb._shade(base_color, 0.86 + 0.26 * t)
        l = mb.add_vertex(center - side * (w * 0.5), col)
        r = mb.add_vertex(center + side * (w * 0.5), col)
        rows.append((l, r))
    tip_c = (Vector(base) + Vector((0.0, 0.0, height))
             + forward * lean)
    tip = mb.add_vertex(tip_c, mb._shade(base_color, 1.12))
    for i in range(segments - 1):
        a = rows[i]
        b = rows[i + 1]
        mb.faces.append((a[0], a[1], b[1], b[0]))
    a = rows[-1]
    mb.faces.append((a[0], a[1], tip))
    mb.faces.append((a[0], tip, a[1]))


def build_bush(seed, variant=0):
    rng = random.Random(seed + variant * 65537)
    mb = MeshBuilder()
    palette = BUSH_TEAL if variant % 2 else BUSH_MAGENTA
    mb.tube([Vector((0.0, 0.0, -0.45)), Vector((0.02, 0.0, 0.5)),
             Vector((0.06, 0.0, 0.9))], [0.28, 0.18, 0.09], TRUNK, rng,
            sides=6, base_color=TRUNK[rng.randrange(len(TRUNK))])
    for i in range(7):
        yaw = TAU * i / 7 + rng.uniform(-0.38, 0.38)
        radial = rng.uniform(0.25, 0.95) if i else 0.0
        z = 1.05 + rng.uniform(-0.2, 0.45)
        _lobe(mb, yaw, radial, z, rng.uniform(0.75, 1.05), rng.uniform(0.32, 0.52),
              rng.uniform(0.20, 0.30), palette, rng, seg=7, rings=3,
              jitter=0.12, puff=(i % 2 == 0))
    for i in range(5):
        yaw = TAU * i / 5 + rng.uniform(-0.3, 0.3)
        _lobe(mb, yaw, 0.35, 0.62 + rng.uniform(-0.1, 0.12),
              rng.uniform(0.85, 1.2), rng.uniform(0.20, 0.30), 0.10,
              palette, rng, seg=6, rings=2, jitter=0.10)
    return mb


def build_grass(seed=11):
    rng = random.Random(seed)
    mb = MeshBuilder()
    # 12 slender blades + 2 broader understory fronds
    for i in range(12):
        ang = TAU * i / 12 + rng.uniform(-0.32, 0.32)
        rad = rng.uniform(0.0, 0.20)
        base = Vector((math.cos(ang) * rad, math.sin(ang) * rad, 0.0))
        _thin_blade(mb, base, ang + rng.uniform(-0.8, 0.8),
                    rng.uniform(0.26, 0.58), rng.uniform(0.024, 0.048),
                    rng.uniform(0.08, 0.24), rng.uniform(0.04, 0.15),
                    GRASS_PALETTE, rng, segments=5)
    for i in range(2):
        ang = rng.uniform(0.0, TAU)
        base = Vector((math.cos(ang) * 0.10, math.sin(ang) * 0.10, 0.0))
        _thin_blade(mb, base, ang, rng.uniform(0.22, 0.36),
                    rng.uniform(0.065, 0.095), rng.uniform(0.10, 0.20),
                    rng.uniform(0.08, 0.18), GRASS_PALETTE, rng, segments=4)
    return mb


def build_flower(seed=13):
    rng = random.Random(seed)
    mb = MeshBuilder()
    mb.tube([Vector((0.0, 0.0, -0.05)), Vector((0.0, 0.02, 0.25)),
             Vector((0.03, 0.0, 0.47))], [0.030, 0.022, 0.016], [STEM], rng,
            sides=6, base_color=STEM)
    # two leaves
    for ly in (0.55, 2.4):
        mb.ellipsoid(Vector((math.cos(ly) * 0.11, math.sin(ly) * 0.11, 0.25)),
                     Vector((0.22, 0.075, 0.028)), [STEM], rng, alpha=0.0,
                     segments=7, rings=2, yaw=ly, base_color=STEM)
    for i in range(7):
        yaw = TAU * i / 7
        c = Vector((math.cos(yaw) * 0.17, math.sin(yaw) * 0.17, 0.53))
        mb.ellipsoid(c, Vector((0.23, 0.065, 0.040)), [PETAL], rng,
                     alpha=1.0, segments=8, rings=3, yaw=yaw, color_scale=1.0,
                     base_color=PETAL)
    for i in range(5):
        yaw = TAU * (i + 0.5) / 5
        c = Vector((math.cos(yaw) * 0.09, math.sin(yaw) * 0.09, 0.59))
        mb.ellipsoid(c, Vector((0.14, 0.048, 0.042)), [PETAL], rng,
                     alpha=1.0, segments=7, rings=3, yaw=yaw, color_scale=1.0,
                     base_color=PETAL)
    mb.ellipsoid(Vector((0.0, 0.0, 0.60)), Vector((0.085, 0.085, 0.080)),
                 [CENTER], rng, alpha=0.0, segments=8, rings=2,
                 base_color=CENTER)
    for i in range(5):
        yaw = TAU * i / 5
        c = Vector((math.cos(yaw) * 0.10, math.sin(yaw) * 0.10, 0.625))
        mb.ellipsoid(c, Vector((0.045, 0.020, 0.045)), [CENTER], rng,
                     alpha=0.0, segments=5, rings=2, yaw=yaw, base_color=CENTER)
    return mb


if __name__ == "__main__":
    main()
