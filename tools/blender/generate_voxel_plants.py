"""
ThreeBody 体素植被资产生成器（Blender 5.x）

用法：
  blender --background --factory-startup --python tools/blender/generate_voxel_plants.py -- --out assets/vegetation

特点：
  - 树木/灌木/岩石由 0.5m 体素组成，只保留外露面（内部面剔除）。
  - 草是一簇细长的面片，花是体素花瓣 + 花茎；都是单网格。
  - 顶点色保存在 COLOR_0 中，alpha 通道的含义：
      树/灌木/岩石/草：0/1（树用它标记叶子，供随风摆动）
      花：1 = 花瓣（可被实例色染色），0 = 花茎/花心
  - 节点原点在树根/草根，Z 轴向上；glTF 导出时自动转成 Godot 的 Y 轴向上。
  - 不导出材质；Godot 侧用统一 ShaderMaterial 覆盖并读取顶点色。

颜色是 sRGB 十六进制转换到线性空间后写入的，确保在 glTF 中保持正确。
"""

import bpy
import math
import random
import sys
from mathutils import Vector

TAU = math.tau
VOXEL = 0.25


# ---------------------------------------------------------------------------
# color helpers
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


OAK_LEAVES = [
    C("#173f1b"), C("#205023"), C("#2b622c"), C("#367435"),
    C("#43833c"), C("#508f42"), C("#609b49"),
]
PINE_LEAVES = [
    C("#12351c"), C("#183f22"), C("#1f4b28"), C("#275a2e"),
    C("#316832"), C("#3b783a"),
]
BUSH_LEAVES = [
    C("#245125"), C("#2e612b"), C("#397132"), C("#447f38"),
    C("#518c3e"), C("#609947"),
]
# 树干/岩石 alpha=0（不随风摆动）；树叶 alpha=1（供 Godot 侧风摆遮罩）。
TRUNK = [
    C("#3e2a1b", 0.0), C("#4b3321", 0.0), C("#573c28", 0.0),
    C("#63462e", 0.0), C("#6f5035", 0.0),
]
BARK_LIGHT = [C("#76583b", 0.0), C("#6a4c31", 0.0)]
ROCK_COLORS = [
    C("#5e5b54", 0.0), C("#69665c", 0.0), C("#747166", 0.0),
    C("#817e71", 0.0), C("#8d897b", 0.0),
]
STEM = C("#2f561c", 0.0)
PETAL_WHITE = (0.95, 0.95, 0.95, 1.0)


# ---------------------------------------------------------------------------
# voxel helpers
# ---------------------------------------------------------------------------

def voxel_key(x: int, y: int, z: int):
    return (x, y, z)


def set_if_empty(voxels, key, color):
    if key not in voxels:
        voxels[key] = color


def fill_cylinder(voxels, z0, z1, r0, r1, colors, rng, overwrite=True):
    """Z 向圆柱，中心在 (0,0)。单位米。"""
    iz0 = int(math.floor(z0 / VOXEL))
    iz1 = int(math.ceil(z1 / VOXEL))
    for iz in range(iz0, iz1 + 1):
        z = iz * VOXEL
        t = 0.0 if z1 <= z0 else max(0.0, min(1.0, (z - z0) / (z1 - z0)))
        r = r0 + (r1 - r0) * t
        ir = int(math.ceil(r / VOXEL))
        for ix in range(-ir, ir + 1):
            for iy in range(-ir, ir + 1):
                x = ix * VOXEL
                y = iy * VOXEL
                if x * x + y * y <= r * r:
                    key = voxel_key(ix, iy, iz)
                    if overwrite or key not in voxels:
                        voxels[key] = rng.choice(colors)


def add_branch(voxels, start, end, radius, rng, colors=TRUNK):
    """从 start 到 end 的体素树枝。"""
    start = Vector(start)
    end = Vector(end)
    seg = end - start
    length = seg.length
    steps = max(1, int(math.ceil(length / (VOXEL * 0.5))))
    for step in range(steps + 1):
        p = start + seg * (step / steps)
        r = radius
        ir = int(math.ceil(r / VOXEL))
        cx = int(round(p.x / VOXEL))
        cy = int(round(p.y / VOXEL))
        cz = int(round(p.z / VOXEL))
        for ix in range(cx - ir, cx + ir + 1):
            for iy in range(cy - ir, cy + ir + 1):
                for iz in range(cz - ir, cz + ir + 1):
                    dx = ix * VOXEL - p.x
                    dy = iy * VOXEL - p.y
                    dz = iz * VOXEL - p.z
                    if dx * dx + dy * dy + dz * dz <= r * r:
                        voxels[voxel_key(ix, iy, iz)] = rng.choice(colors)


def leaf_color(palette, z, z_min, z_max, rng):
    t = 0.0 if z_max <= z_min else max(0.0, min(1.0, (z - z_min) / (z_max - z_min)))
    # 越高越亮，但每个体素保留随机性。
    weighted = t * 0.65 + rng.random() * 0.55
    idx = int(max(0.0, min(0.999, weighted)) * len(palette))
    return palette[idx]


def fill_leaf_ellipsoid(voxels, center, radii, palette, z_min, z_max, rng,
                        edge_keep=0.72, overwrite=False):
    cx, cy, cz = center
    rx, ry, rz = radii
    ix0 = int(math.floor((cx - rx) / VOXEL))
    ix1 = int(math.ceil((cx + rx) / VOXEL))
    iy0 = int(math.floor((cy - ry) / VOXEL))
    iy1 = int(math.ceil((cy + ry) / VOXEL))
    iz0 = int(math.floor((cz - rz) / VOXEL))
    iz1 = int(math.ceil((cz + rz) / VOXEL))
    for ix in range(ix0, ix1 + 1):
        x = ix * VOXEL
        for iy in range(iy0, iy1 + 1):
            y = iy * VOXEL
            for iz in range(iz0, iz1 + 1):
                z = iz * VOXEL
                dx = (x - cx) / rx
                dy = (y - cy) / ry
                dz = (z - cz) / rz
                q = dx * dx + dy * dy + dz * dz
                if q > 1.0:
                    continue
                # 内部填实，外壳随机缺一点，形成体素团簇的边缘。
                if q > 0.70 and rng.random() > edge_keep:
                    continue
                key = voxel_key(ix, iy, iz)
                if not overwrite and key in voxels:
                    continue
                voxels[key] = leaf_color(palette, z, z_min, z_max, rng)


def fill_boulder(voxels, center, radii, rng, palette=ROCK_COLORS):
    cx, cy, cz = center
    rx, ry, rz = radii
    ix0 = int(math.floor((cx - rx) / VOXEL))
    ix1 = int(math.ceil((cx + rx) / VOXEL))
    iy0 = int(math.floor((cy - ry) / VOXEL))
    iy1 = int(math.ceil((cy + ry) / VOXEL))
    iz0 = int(math.floor((cz - rz) / VOXEL))
    iz1 = int(math.ceil((cz + rz) / VOXEL))
    for ix in range(ix0, ix1 + 1):
        x = ix * VOXEL
        for iy in range(iy0, iy1 + 1):
            y = iy * VOXEL
            for iz in range(iz0, iz1 + 1):
                z = iz * VOXEL
                q = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((z - cz) / rz) ** 2
                if q > 1.0:
                    continue
                if q > 0.65 and rng.random() > 0.75:
                    continue
                voxels[voxel_key(ix, iy, iz)] = rng.choice(palette)


# ---------------------------------------------------------------------------
# tree generators
# ---------------------------------------------------------------------------

def build_oak(seed, variant=0, tall=False):
    rng = random.Random(seed + variant * 7919)
    voxels = {}

    trunk_h = 6.0 if tall else 4.4
    base_r = 0.55 if tall else 0.50
    top_r = 0.28

    # 树干
    fill_cylinder(voxels, -0.5, 0.8, base_r * 1.55, base_r, TRUNK, rng)
    fill_cylinder(voxels, 0.0, trunk_h, base_r, top_r, TRUNK, rng)

    canopy_z = 8.0 if tall else 6.3
    spread = 2.4 if tall else 2.7
    cluster_r = 2.1 if tall else 2.5
    canopy_top = canopy_z + 2.0

    # 主枝 + 叶团
    clusters = [(0.0, 0.0, canopy_z + 0.3, cluster_r * 1.15, cluster_r * 1.15, 1.55)]
    count = 6 if tall else 7
    for i in range(count):
        ang = TAU * i / count + rng.uniform(-0.28, 0.28)
        rad = rng.uniform(spread * 0.40, spread)
        c = (
            math.cos(ang) * rad,
            math.sin(ang) * rad,
            canopy_z + rng.uniform(-0.8, 1.3),
            rng.uniform(1.35, 2.0) * (0.9 if tall else 1.0),
            rng.uniform(1.35, 2.0) * (0.9 if tall else 1.0),
            rng.uniform(1.0, 1.45),
        )
        clusters.append(c)
        add_branch(voxels, (0.0, 0.0, trunk_h - rng.uniform(0.4, 1.0)), c[:3],
                   rng.uniform(0.10, 0.17), rng)

    # 顶部枝条与叶团
    add_branch(voxels, (0.0, 0.0, trunk_h), (0.0, 0.0, canopy_z + 0.8),
               rng.uniform(0.11, 0.16), rng)

    for (cx, cy, cz, rx, ry, rz) in clusters:
        fill_leaf_ellipsoid(
            voxels, (cx, cy, cz), (rx, ry, rz), OAK_LEAVES,
            canopy_z - 2.0, canopy_top, rng,
        )

    return voxels


def build_pine(seed, variant=0):
    rng = random.Random(seed + variant * 104729)
    voxels = {}
    trunk_h = 10.2
    base_r = 0.58
    fill_cylinder(voxels, -0.5, 0.9, base_r * 1.5, base_r, TRUNK, rng)
    fill_cylinder(voxels, 0.0, trunk_h, base_r, 0.26, TRUNK, rng)

    # 锥形针叶层：下宽上窄，一层层略微隆起。
    z0 = 2.0
    z1 = 10.3
    phase = rng.uniform(-0.4, 0.4)
    for iz in range(int(math.floor(z0 / VOXEL)), int(math.ceil(z1 / VOXEL)) + 1):
        z = iz * VOXEL
        if z < z0 or z > z1:
            continue
        t = (z - z0) / (z1 - z0)
        r = 2.9 * (1.0 - t) + 0.28
        # 每隔约 0.9m 向外鼓一圈，形成松树的层叠感。
        r *= 1.0 + 0.08 * math.sin((z + phase) * 5.5)
        ir = int(math.ceil(r / VOXEL))
        for ix in range(-ir, ir + 1):
            for iy in range(-ir, ir + 1):
                x = ix * VOXEL
                y = iy * VOXEL
                dist = math.sqrt(x * x + y * y)
                if dist > r:
                    continue
                # 外壳随机削掉一点；内部保持实心，只生成外露面的网格。
                if dist > r * 0.78 and rng.random() > 0.78:
                    continue
                voxels[voxel_key(ix, iy, iz)] = leaf_color(
                    PINE_LEAVES, z, z0, z1, rng
                )
    return voxels


def build_bush(seed, variant=0):
    rng = random.Random(seed + variant * 65537)
    voxels = {}
    fill_cylinder(voxels, -0.5, 0.9, 0.30, 0.22, TRUNK, rng)
    # 2~3 个低矮叶团
    blobs = [
        (0.0, 0.0, 1.15, 1.35, 1.25, 0.95),
        (rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), 1.0, 1.15, 1.1, 0.8),
        (rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), 1.35, 1.15, 1.15, 0.85),
    ]
    for blob in blobs:
        cx, cy, cz, rx, ry, rz = blob
        add_branch(voxels, (0.0, 0.0, 0.4), (cx, cy, cz), 0.10, rng)
        fill_leaf_ellipsoid(
            voxels, (cx, cy, cz), (rx, ry, rz), BUSH_LEAVES,
            0.1, 2.3, rng, edge_keep=0.78,
        )
    return voxels


def build_rock(seed, variant=0):
    rng = random.Random(seed + variant * 31337)
    voxels = {}
    # 主岩体 + 两个小凸起
    fill_boulder(voxels, (0.0, 0.0, 0.2), (1.35, 1.05, 0.85), rng)
    fill_boulder(voxels, (rng.uniform(-0.9, 0.9), rng.uniform(-0.6, 0.6), 0.35),
                 (0.8, 0.9, 0.65), rng)
    return voxels


# ---------------------------------------------------------------------------
# grass / flower meshes
# ---------------------------------------------------------------------------

class MeshBuilder:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.colors = []

    def quad(self, p0, p1, p2, p3, c0, c1, c2, c3):
        base = len(self.verts)
        self.verts.extend([tuple(p0), tuple(p1), tuple(p2), tuple(p3)])
        self.faces.append((base, base + 1, base + 2, base + 3))
        self.colors.extend([c0, c1, c2, c3])

    def tri(self, p0, p1, p2, c0, c1, c2):
        base = len(self.verts)
        self.verts.extend([tuple(p0), tuple(p1), tuple(p2)])
        self.faces.append((base, base + 1, base + 2))
        self.colors.extend([c0, c1, c2])

    def quad_outward(self, p0, p1, p2, p3, c0, c1, c2, c3, outward):
        """按 outward 自动校正四边形的绕序，避免盒子面朝里。"""
        normal = (Vector(p1) - Vector(p0)).cross(Vector(p2) - Vector(p0))
        if normal.dot(Vector(outward)) < 0.0:
            p1, p3 = p3, p1
            c1, c3 = c3, c1
        self.quad(p0, p1, p2, p3, c0, c1, c2, c3)

    def box(self, center_xy, size_x, size_y, z0, z1, color_bottom, color_top, include_bottom=False):
        """竖直方柱：四个侧面 + 顶面；侧面按高度从 bottom 渐变到 top。"""
        cx, cy = center_xy
        hx = size_x * 0.5
        hy = size_y * 0.5
        cb = color_bottom
        ct = color_top
        # 侧面：每个侧面底边用 cb，顶边用 ct
        self.quad_outward(
            (cx + hx, cy - hy, z0), (cx + hx, cy + hy, z0),
            (cx + hx, cy + hy, z1), (cx + hx, cy - hy, z1),
            cb, cb, ct, ct, (1, 0, 0),
        )
        self.quad_outward(
            (cx - hx, cy + hy, z0), (cx - hx, cy - hy, z0),
            (cx - hx, cy - hy, z1), (cx - hx, cy + hy, z1),
            cb, cb, ct, ct, (-1, 0, 0),
        )
        self.quad_outward(
            (cx + hx, cy + hy, z0), (cx - hx, cy + hy, z0),
            (cx - hx, cy + hy, z1), (cx + hx, cy + hy, z1),
            cb, cb, ct, ct, (0, 1, 0),
        )
        self.quad_outward(
            (cx - hx, cy - hy, z0), (cx + hx, cy - hy, z0),
            (cx + hx, cy - hy, z1), (cx - hx, cy - hy, z1),
            cb, cb, ct, ct, (0, -1, 0),
        )
        # 顶面
        self.quad_outward(
            (cx - hx, cy - hy, z1), (cx + hx, cy - hy, z1),
            (cx + hx, cy + hy, z1), (cx - hx, cy + hy, z1),
            ct, ct, ct, ct, (0, 0, 1),
        )
        if include_bottom:
            self.quad_outward(
                (cx - hx, cy - hy, z0), (cx - hx, cy + hy, z0),
                (cx + hx, cy + hy, z0), (cx + hx, cy - hy, z0),
                cb, cb, cb, cb, (0, 0, -1),
            )

    def cube(self, center, size, color, alpha):
        c = (color[0], color[1], color[2], alpha)
        h = size * 0.5
        # 6 个面：n 是半边长向量，u/v 是面内两条边，u x v = n 的方向。
        faces = [
            ((h, 0, 0), (0, 0, h), (0, h, 0)),
            ((-h, 0, 0), (0, 0, -h), (0, h, 0)),
            ((0, h, 0), (h, 0, 0), (0, 0, h)),
            ((0, -h, 0), (h, 0, 0), (0, 0, -h)),
            ((0, 0, h), (h, 0, 0), (0, h, 0)),
            ((0, 0, -h), (h, 0, 0), (0, -h, 0)),
        ]
        for (n, u, v) in faces:
            n = Vector(n)
            u = Vector(u)
            v = Vector(v)
            fc = Vector(center) + n
            c0 = fc - u - v
            c1 = fc + u - v
            c2 = fc + u + v
            c3 = fc - u + v
            # 确保绕序朝外。
            normal = (c1 - c0).cross(c2 - c0)
            if normal.dot(n) < 0.0:
                c1, c3 = c3, c1
            self.quad(c0, c1, c2, c3, c, c, c, c)


GRASS_PALETTES = [
    (C("#163010"), C("#2f501a"), C("#4a7024")),
    (C("#1a3612"), C("#34571b"), C("#507526")),
    (C("#1e3914"), C("#3a5e1f"), C("#547a29")),
    (C("#1c3a13"), C("#365a1c"), C("#4c7024")),
    (C("#223d15"), C("#406323"), C("#5b7d2d")),
]


def build_grass(seed=1):
    """微体素草：每丛 10 根细方柱草叶，2 根带台阶，其余为单段细叶。

    旧版平面片像纸；上一版 6 根粗方柱像绿色木桩。这里把草叶截面压细到
    2~6cm，靠数量、层次和真实侧面法线表现体积，而不是靠单根粗柱。
    """
    rng = random.Random(seed)
    mb = MeshBuilder()

    # 2 根带台阶的叶 + 8 根单段细叶。
    for i in range(10):
        cx = rng.uniform(-0.16, 0.16)
        cy = rng.uniform(-0.16, 0.16)
        pal = GRASS_PALETTES[rng.randrange(len(GRASS_PALETTES))]

        if i < 2:
            # 下段：3~9cm 见方；上段再收窄并轻微错开，形成体素台阶。
            base_h = rng.uniform(0.14, 0.26)
            base_w = rng.uniform(0.06, 0.10)
            base_d = rng.uniform(0.03, 0.045)
            mb.box((cx, cy), base_w, base_d, 0.0, base_h, pal[0], pal[1])

            off_ang = rng.uniform(0.0, TAU)
            off_len = rng.uniform(0.025, 0.055)
            top_cx = cx + math.cos(off_ang) * off_len
            top_cy = cy + math.sin(off_ang) * off_len
            top_w = rng.uniform(0.025, 0.05)
            top_d = rng.uniform(0.02, 0.03)
            top_h = rng.uniform(0.18, 0.40)
            mb.box((top_cx, top_cy), top_w, top_d, base_h, base_h + top_h, pal[1], pal[2])
        else:
            # 单段细叶：宽 3~6cm，厚 2~3.5cm，高度变化拉大。
            height = rng.uniform(0.20, 0.62)
            width = rng.uniform(0.035, 0.065)
            depth = rng.uniform(0.022, 0.035)
            mb.box((cx, cy), width, depth, 0.0, height, pal[0], pal[2])

    return mb


def build_flower(seed=2):
    rng = random.Random(seed)
    mb = MeshBuilder()
    stem = C("#2f561c", 0.0)
    # 花茎也做成 3D 细方柱，而不是十字平面。
    mb.box((0.0, 0.0), 0.055, 0.055, 0.0, 0.56, stem, stem)
    # 体素花瓣：5 片灰色（Godot 侧用实例色染成黄/白/粉/蓝等）
    petal = (0.92, 0.92, 0.92, 1.0)
    for i in range(5):
        ang = TAU * i / 5.0 + 0.15
        c = (math.cos(ang) * 0.14, math.sin(ang) * 0.14, 0.60)
        mb.cube(c, 0.135, petal[:3], 1.0)
    # 花心，固定暖黄色，不参与实例染色
    mb.cube((0.0, 0.0, 0.57), 0.11, (0.82, 0.56, 0.08), 0.0)
    return mb


# ---------------------------------------------------------------------------
# mesh creation / export
# ---------------------------------------------------------------------------

def _face_directions():
    # (normal, tangent u, tangent v)，u x v = normal
    return [
        (Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))),
        (Vector((-1, 0, 0)), Vector((0, 0, 1)), Vector((0, 1, 0))),
        (Vector((0, 1, 0)), Vector((0, 0, 1)), Vector((1, 0, 0))),
        (Vector((0, -1, 0)), Vector((1, 0, 0)), Vector((0, 0, 1))),
        (Vector((0, 0, 1)), Vector((1, 0, 0)), Vector((0, 1, 0))),
        (Vector((0, 0, -1)), Vector((0, 1, 0)), Vector((1, 0, 0))),
    ]


def voxel_mesh_data(voxels):
    verts = []
    faces = []
    colors = []
    dirs = _face_directions()
    h = VOXEL * 0.5
    for (ix, iy, iz), color in voxels.items():
        center = Vector((ix * VOXEL, iy * VOXEL, iz * VOXEL))
        for n, u, v in dirs:
            nk = (ix + int(round(n.x)), iy + int(round(n.y)), iz + int(round(n.z)))
            if nk in voxels:
                continue
            fc = center + n * h
            c0 = fc - u * h - v * h
            c1 = fc + u * h - v * h
            c2 = fc + u * h + v * h
            c3 = fc - u * h + v * h
            # 如果绕序反了，翻转一下（保证正反面）。
            normal = (c1 - c0).cross(c2 - c0)
            if normal.dot(n) < 0.0:
                c1, c3 = c3, c1
            base = len(verts)
            verts.extend([tuple(c0), tuple(c1), tuple(c2), tuple(c3)])
            faces.append((base, base + 1, base + 2, base + 3))
            colors.extend([color, color, color, color])
    return verts, faces, colors


def make_mesh_object(verts, faces, colors, name):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update(calc_edges=True)
    # 顶点色：每个面四个顶点各自一份，保持硬边体素感。
    attr = mesh.color_attributes.new(name="Col", type="FLOAT_COLOR", domain="CORNER")
    flat = []
    for c in colors:
        flat.extend((float(c[0]), float(c[1]), float(c[2]), float(c[3])))
    attr.data.foreach_set("color", flat)
    try:
        mesh.color_attributes.active_color = attr
    except Exception:
        pass
    for poly in mesh.polygons:
        poly.use_smooth = False
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for mesh in list(bpy.data.meshes):
        if mesh.users == 0:
            bpy.data.meshes.remove(mesh)


def export_asset(name, verts, faces, colors, out_dir):
    obj = make_mesh_object(verts, faces, colors, name)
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
    print(f"[plants] exported {name}.glb  verts={len(verts)} faces={len(faces)}")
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

    # 树
    for name, builder in [
        ("tree_oak_a", lambda: build_oak(101, 0)),
        ("tree_oak_b", lambda: build_oak(202, 1)),
        ("tree_oak_tall_a", lambda: build_oak(303, 2, tall=True)),
        ("tree_pine_a", lambda: build_pine(404, 0)),
        ("tree_pine_b", lambda: build_pine(505, 1)),
        ("bush_a", lambda: build_bush(606, 0)),
        ("bush_b", lambda: build_bush(707, 1)),
        ("rock_a", lambda: build_rock(808, 0)),
        ("rock_b", lambda: build_rock(909, 1)),
    ]:
        voxels = builder()
        verts, faces, colors = voxel_mesh_data(voxels)
        export_asset(name, verts, faces, colors, out_dir)

    # 草
    mb = build_grass(11)
    export_asset("grass_tuft", mb.verts, mb.faces, mb.colors, out_dir)

    # 花
    mb = build_flower(13)
    export_asset("flower", mb.verts, mb.faces, mb.colors, out_dir)

    print("[plants] done")


if __name__ == "__main__":
    main()
