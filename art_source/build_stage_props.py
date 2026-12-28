#!/usr/bin/env python3
"""Procedural glTF 2.0 (.glb) stylized hero prop builder for Stages 2-4.

Outputs chunky, rounded, vertex-colored (COLOR_0) meshes matching the exact
cartoon_paint.gdshader / VisualAssets.cartoon_cast() pipeline used by
mart_penguin.glb and the Stage 1 Blender cast.
"""

import json
import math
import os
import struct
from typing import List, Tuple

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "models")


def hex_srgb_to_linear(hex_str: str) -> Tuple[float, float, float, float]:
    h = hex_str.lstrip("#")
    r = int(h[0:2], 16) / 255.0
    g = int(h[2:4], 16) / 255.0
    b = int(h[4:6], 16) / 255.0

    def to_lin(c: float) -> float:
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (to_lin(r), to_lin(g), to_lin(b), 1.0)


def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_norm(v):
    l = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    if l < 1e-8:
        return (0.0, 1.0, 0.0)
    return (v[0] / l, v[1] / l, v[2] / l)


def rot_xyz(v, rx, ry, rz):
    x, y, z = v
    if rx:
        c, s = math.cos(rx), math.sin(rx)
        y, z = y * c - z * s, y * s + z * c
    if ry:
        c, s = math.cos(ry), math.sin(ry)
        x, z = x * c + z * s, -x * s + z * c
    if rz:
        c, s = math.cos(rz), math.sin(rz)
        x, y = x * c - y * s, x * s + y * c
    return (x, y, z)


class MeshBuilder:
    def __init__(self, name: str):
        self.name = name
        self.positions: List[Tuple[float, float, float]] = []
        self.normals: List[Tuple[float, float, float]] = []
        self.colors: List[Tuple[float, float, float, float]] = []
        self.indices: List[int] = []

    def _xform_append(self, verts, norms, tris, color_hex, pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
        col = hex_srgb_to_linear(color_hex)
        base = len(self.positions)
        rx, ry, rz = rot
        sx, sy, sz = scale
        px, py, pz = pos
        inv_sx = 1.0 / sx if abs(sx) > 1e-6 else 1.0
        inv_sy = 1.0 / sy if abs(sy) > 1e-6 else 1.0
        inv_sz = 1.0 / sz if abs(sz) > 1e-6 else 1.0
        for v, n in zip(verts, norms):
            sv = (v[0] * sx, v[1] * sy, v[2] * sz)
            rv = rot_xyz(sv, rx, ry, rz)
            self.positions.append((rv[0] + px, rv[1] + py, rv[2] + pz))
            sn = v_norm((n[0] * inv_sx, n[1] * inv_sy, n[2] * inv_sz))
            self.normals.append(v_norm(rot_xyz(sn, rx, ry, rz)))
            self.colors.append(col)
        for a, b, c in tris:
            self.indices.extend([base + a, base + b, base + c])

    def add_lathe(
        self,
        profile: List[Tuple[float, float]],
        segments: int,
        color_hex: str,
        pos=(0, 0, 0),
        rot=(0, 0, 0),
        scale=(1, 1, 1),
        smooth_profile: bool = True,
    ):
        """Revolve a 2D (radius, y) profile around Y axis with outward CCW winding."""
        n_prof = len(profile)
        # Compute 2D outward profile normals
        prof_n = []
        for i in range(n_prof):
            r0, y0 = profile[max(0, i - 1)]
            r1, y1 = profile[min(n_prof - 1, i + 1)]
            dr = r1 - r0
            dy = y1 - y0
            # Outward normal for ascending y is (dy, -dr)
            ln = math.hypot(dr, dy)
            if ln < 1e-7:
                prof_n.append((1.0, 0.0))
            else:
                prof_n.append((dy / ln, -dr / ln))

        verts = []
        norms = []
        tris = []
        for i in range(n_prof):
            r, y = profile[i]
            nr, ny = prof_n[i]
            for s in range(segments):
                ang = (s / segments) * math.tau
                ca, sa = math.cos(ang), math.sin(ang)
                verts.append((r * ca, y, r * sa))
                if r < 1e-5:
                    norms.append((0.0, 1.0 if ny >= 0 else -1.0, 0.0))
                else:
                    norms.append(v_norm((nr * ca, ny, nr * sa)))

        for i in range(n_prof - 1):
            r_cur = profile[i][0]
            r_nxt = profile[i + 1][0]
            if r_cur < 1e-5 and r_nxt < 1e-5:
                continue
            for s in range(segments):
                s2 = (s + 1) % segments
                a = i * segments + s
                b = i * segments + s2
                c = (i + 1) * segments + s2
                d = (i + 1) * segments + s
                # glTF CCW outward winding: (a, d, c) and (a, c, b) for standard (r*cos, y, r*sin)
                if r_cur > 1e-5:
                    tris.append((a, c, b))
                if r_nxt > 1e-5:
                    tris.append((a, d, c))

        if not smooth_profile:
            # Flat-shaded per-triangle copy for crisp edges
            f_verts, f_norms, f_tris = [], [], []
            for a, b, c in tris:
                va, vb, vc = verts[a], verts[b], verts[c]
                fn = v_norm(v_cross(v_sub(vb, va), v_sub(vc, va)))
                k = len(f_verts)
                f_verts.extend([va, vb, vc])
                f_norms.extend([fn, fn, fn])
                f_tris.append((k, k + 1, k + 2))
            verts, norms, tris = f_verts, f_norms, f_tris

        self._xform_append(verts, norms, tris, color_hex, pos, rot, scale)

    def add_sphere(self, radius: float, color_hex: str, pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), segs=20, rings=12):
        prof = []
        for i in range(rings + 1):
            t = -math.pi * 0.5 + math.pi * (i / rings)
            r = max(0.0, math.cos(t) * radius)
            y = math.sin(t) * radius
            prof.append((r, y))
        self.add_lathe(prof, segs, color_hex, pos, rot, scale)

    def add_torus(self, major_r: float, minor_r: float, color_hex: str, pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), maj_s=28, min_s=12):
        verts, norms, tris = [], [], []
        for i in range(maj_s):
            u = (i / maj_s) * math.tau
            cu, su = math.cos(u), math.sin(u)
            for j in range(min_s):
                v = (j / min_s) * math.tau
                cv, sv = math.cos(v), math.sin(v)
                r = major_r + minor_r * cv
                verts.append((r * cu, minor_r * sv, r * su))
                norms.append(v_norm((cv * cu, sv, cv * su)))
        for i in range(maj_s):
            i2 = (i + 1) % maj_s
            for j in range(min_s):
                j2 = (j + 1) % min_s
                a = i * min_s + j
                b = i2 * min_s + j
                c = i2 * min_s + j2
                d = i * min_s + j2
                tris.append((a, c, b))
                tris.append((a, d, c))
        self._xform_append(verts, norms, tris, color_hex, pos, rot, scale)

    def add_rounded_box(self, size, bevel: float, color_hex: str, pos=(0, 0, 0), rot=(0, 0, 0)):
        """Superellipsoid-like chunky rounded box matching Godot MeshKit.rounded_box."""
        sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        b = min(bevel, sx * 0.45, sy * 0.45, sz * 0.45)
        ix, iy, iz = sx - b, sy - b, sz - b
        # Build by deforming a subdivided unit cube's spherical shell onto box+bevel
        n = 4
        verts, norms, tris = [], [], []

        def emit_face(u_axis, v_axis, w_axis):
            base = len(verts)
            for j in range(n + 1):
                vv = -1.0 + 2.0 * (j / n)
                for i in range(n + 1):
                    uu = -1.0 + 2.0 * (i / n)
                    d = v_norm((
                        u_axis[0] * uu + v_axis[0] * vv + w_axis[0],
                        u_axis[1] * uu + v_axis[1] * vv + w_axis[1],
                        u_axis[2] * uu + v_axis[2] * vv + w_axis[2],
                    ))
                    # Clamp core + add bevel sphere offset
                    cx = max(-ix, min(ix, d[0] * sx * 1.35))
                    cy = max(-iy, min(iy, d[1] * sy * 1.35))
                    cz = max(-iz, min(iz, d[2] * sz * 1.35))
                    # Blend outward normal smoothly
                    px = (ix if d[0] > 0 else -ix) * min(1.0, abs(d[0]) * 1.8)
                    py = (iy if d[1] > 0 else -iy) * min(1.0, abs(d[1]) * 1.8)
                    pz = (iz if d[2] > 0 else -iz) * min(1.0, abs(d[2]) * 1.8)
                    px = max(-ix, min(ix, cx))
                    py = max(-iy, min(iy, cy))
                    pz = max(-iz, min(iz, cz))
                    verts.append((px + d[0] * b, py + d[1] * b, pz + d[2] * b))
                    norms.append(d)
            for j in range(n):
                for i in range(n):
                    a = base + j * (n + 1) + i
                    b0 = a + 1
                    c = a + (n + 1) + 1
                    d0 = a + (n + 1)
                    tris.append((a, b0, c))
                    tris.append((a, c, d0))

        # 6 faces with CCW outward winding (u x v = w)
        emit_face((1, 0, 0), (0, 1, 0), (0, 0, 1))    # +Z
        emit_face((-1, 0, 0), (0, 1, 0), (0, 0, -1))  # -Z
        emit_face((0, 0, -1), (0, 1, 0), (1, 0, 0))   # +X
        emit_face((0, 0, 1), (0, 1, 0), (-1, 0, 0))   # -X
        emit_face((1, 0, 0), (0, 0, -1), (0, 1, 0))   # +Y
        emit_face((1, 0, 0), (0, 0, 1), (0, -1, 0))   # -Y
        self._xform_append(verts, norms, tris, color_hex, pos, rot)

    def add_cylinder(self, r_bot: float, r_top: float, height: float, color_hex: str, pos=(0, 0, 0), rot=(0, 0, 0), segs=24, bevel=0.02):
        h2 = height * 0.5
        b = min(bevel, height * 0.2, max(r_bot, r_top) * 0.25)
        prof = [
            (0.0, -h2),
            (max(0.002, r_bot - b), -h2),
            (r_bot, -h2 + b),
            (r_top, h2 - b),
            (max(0.002, r_top - b), h2),
            (0.0, h2),
        ]
        self.add_lathe(prof, segs, color_hex, pos, rot)

    def add_tube_curve(self, points: List[Tuple[float, float, float]], radius: float, color_hex: str, segs=12):
        """Sweep a circular cross-section along a 3D polyline (for curved handles & pipes)."""
        verts, norms, tris = [], [], []
        n_pts = len(points)
        for idx, p in enumerate(points):
            if idx == 0:
                t = v_norm(v_sub(points[1], points[0]))
            elif idx == n_pts - 1:
                t = v_norm(v_sub(points[-1], points[-2]))
            else:
                t = v_norm(v_sub(points[idx + 1], points[idx - 1]))
            up = (0.0, 0.0, 1.0) if abs(t[2]) < 0.85 else (1.0, 0.0, 0.0)
            u = v_norm(v_cross(up, t))
            v = v_norm(v_cross(t, u))
            for s in range(segs):
                ang = (s / segs) * math.tau
                ca, sa = math.cos(ang), math.sin(ang)
                n_vec = v_norm((u[0] * ca + v[0] * sa, u[1] * ca + v[1] * sa, u[2] * ca + v[2] * sa))
                verts.append((p[0] + n_vec[0] * radius, p[1] + n_vec[1] * radius, p[2] + n_vec[2] * radius))
                norms.append(n_vec)
        for idx in range(n_pts - 1):
            for s in range(segs):
                s2 = (s + 1) % segs
                a = idx * segs + s
                b = idx * segs + s2
                c = (idx + 1) * segs + s2
                d = (idx + 1) * segs + s
                tris.append((a, b, c))
                tris.append((a, c, d))
        self._xform_append(verts, norms, tris, color_hex)

    def export_glb(self, path: str, roughness: float = 0.45):
        n_v = len(self.positions)
        n_i = len(self.indices)
        assert n_v > 0 and n_i > 0 and n_i % 3 == 0

        # Pack binary buffers (all 4-byte aligned)
        pos_bytes = bytearray()
        norm_bytes = bytearray()
        col_bytes = bytearray()
        min_p = [1e9, 1e9, 1e9]
        max_p = [-1e9, -1e9, -1e9]

        for p, n, c in zip(self.positions, self.normals, self.colors):
            for k in range(3):
                if p[k] < min_p[k]:
                    min_p[k] = p[k]
                if p[k] > max_p[k]:
                    max_p[k] = p[k]
            pos_bytes += struct.pack("<3f", *p)
            norm_bytes += struct.pack("<3f", *n)
            col_bytes += struct.pack("<4f", *c)

        use_u32 = n_v > 65535
        idx_fmt = "<I" if use_u32 else "<H"
        idx_comp = 5125 if use_u32 else 5123
        idx_bytes = bytearray()
        for ix in self.indices:
            idx_bytes += struct.pack(idx_fmt, ix)
        while len(idx_bytes) % 4 != 0:
            idx_bytes.append(0)

        off_pos = 0
        off_norm = len(pos_bytes)
        off_col = off_norm + len(norm_bytes)
        off_idx = off_col + len(col_bytes)
        bin_blob = bytes(pos_bytes + norm_bytes + col_bytes + idx_bytes)

        gltf = {
            "asset": {"version": "2.0", "generator": "TotallyEarthling StagePropBuilder"},
            "scene": 0,
            "scenes": [{"name": "Scene", "nodes": [0]}],
            "nodes": [{"name": self.name, "mesh": 0}],
            "materials": [
                {
                    "name": "StylizedToonPaint",
                    "doubleSided": True,
                    "pbrMetallicRoughness": {
                        "baseColorFactor": [1.0, 1.0, 1.0, 1.0],
                        "metallicFactor": 0.0,
                        "roughnessFactor": roughness,
                    },
                }
            ],
            "meshes": [
                {
                    "name": self.name,
                    "primitives": [
                        {
                            "attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2},
                            "indices": 3,
                            "material": 0,
                            "mode": 4,
                        }
                    ],
                }
            ],
            "buffers": [{"byteLength": len(bin_blob)}],
            "bufferViews": [
                {"buffer": 0, "byteOffset": off_pos, "byteLength": len(pos_bytes), "target": 34962},
                {"buffer": 0, "byteOffset": off_norm, "byteLength": len(norm_bytes), "target": 34962},
                {"buffer": 0, "byteOffset": off_col, "byteLength": len(col_bytes), "target": 34962},
                {"buffer": 0, "byteOffset": off_idx, "byteLength": len(idx_bytes), "target": 34963},
            ],
            "accessors": [
                {
                    "bufferView": 0,
                    "componentType": 5126,
                    "count": n_v,
                    "type": "VEC3",
                    "min": [round(x, 6) for x in min_p],
                    "max": [round(x, 6) for x in max_p],
                },
                {"bufferView": 1, "componentType": 5126, "count": n_v, "type": "VEC3"},
                {"buffer": 2, "componentType": 5126, "count": n_v, "type": "VEC4"},
                {"bufferView": 3, "componentType": idx_comp, "count": n_i, "type": "SCALAR"},
            ],
        }

        json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
        while len(json_bytes) % 4 != 0:
            json_bytes += b" "

        total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_blob)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, total_len))
            f.write(struct.pack("<I4s", len(json_bytes), b"JSON"))
            f.write(json_bytes)
            f.write(struct.pack("<I4s", len(bin_blob), b"BIN\x00"))
            f.write(bin_blob)
        print(f"Exported {os.path.basename(path)}: {n_v} verts, {n_i // 3} tris, {total_len} bytes")


def build_frost_turbine() -> MeshBuilder:
    """Stage 2: Wall-mounted cryo exhaust turbine shroud + curved aero blades."""
    m = MeshBuilder("FrostTurbine")
    # Outer beveled square mounting backplate
    m.add_rounded_box((2.15, 2.15, 0.24), 0.14, "234666", pos=(0, 0, -0.10))
    # Corner mounting bolts
    for sx in (-0.86, 0.86):
        for sy in (-0.86, 0.86):
            m.add_cylinder(0.11, 0.10, 0.14, "ffc633", pos=(sx, sy, 0.05), rot=(math.pi * 0.5, 0, 0), segs=12, bevel=0.025)
    # Chunky circular intake cowling (oriented along +Z)
    m.add_torus(0.86, 0.18, "4679a0", pos=(0, 0, 0.14), rot=(math.pi * 0.5, 0, 0), maj_s=32, min_s=14)
    m.add_torus(0.75, 0.07, "93ecff", pos=(0, 0, 0.28), rot=(math.pi * 0.5, 0, 0), maj_s=32, min_s=10)
    # Recessed dark backing cavity
    m.add_cylinder(0.76, 0.76, 0.10, "192d49", pos=(0, 0, 0.04), rot=(math.pi * 0.5, 0, 0), segs=28, bevel=0.01)
    # Center spinner hub + orange-gold aero blades
    m.add_sphere(0.24, "e6f7fe", pos=(0, 0, 0.24), scale=(1.0, 1.0, 0.85), segs=20, rings=10)
    m.add_torus(0.23, 0.04, "ffc633", pos=(0, 0, 0.20), rot=(math.pi * 0.5, 0, 0), maj_s=20, min_s=8)
    for k in range(6):
        ang = k * (math.tau / 6.0)
        bx, by = math.cos(ang) * 0.44, math.sin(ang) * 0.44
        m.add_rounded_box((0.52, 0.18, 0.055), 0.03, "ff833b" if k % 2 == 0 else "ffc633", pos=(bx, by, 0.17), rot=(0.32, 0.0, ang))
    # Protective cross-grille bars
    for ang in (0.0, math.pi * 0.5):
        m.add_rounded_box((1.56, 0.055, 0.055), 0.02, "b6dfed", pos=(0, 0, 0.31), rot=(0, 0, ang))
    return m


def smooth_polyline(ctrl: List[Tuple[float, float, float]], subdivisions: int = 8) -> List[Tuple[float, float, float]]:
    """Chaikin corner-cutting subdivision for silky-smooth cartoon handles and pipes."""
    pts = list(ctrl)
    for _ in range(3):
        nxt = [pts[0]]
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            q = (a[0] * 0.75 + b[0] * 0.25, a[1] * 0.75 + b[1] * 0.25, a[2] * 0.75 + b[2] * 0.25)
            r = (a[0] * 0.25 + b[0] * 0.75, a[1] * 0.25 + b[1] * 0.75, a[2] * 0.25 + b[2] * 0.75)
            nxt.extend([q, r])
        nxt.append(pts[-1])
        pts = nxt
    return pts


def build_frost_cryo_pod() -> MeshBuilder:
    """Stage 2: Sculpted cryo-canister pod with domed caps, valve wheel & frost sight glass."""
    m = MeshBuilder("FrostCryoPod")
    # Tripod base ring & feet
    m.add_cylinder(0.62, 0.56, 0.18, "234666", pos=(0, 0.09, 0), segs=28, bevel=0.03)
    for k in range(3):
        ang = k * (math.tau / 3.0) + 0.5
        m.add_rounded_box((0.26, 0.24, 0.34), 0.06, "192d49", pos=(math.cos(ang) * 0.50, 0.12, math.sin(ang) * 0.50), rot=(0, -ang, 0))
    # Sculpted rounded tank body (smooth dome lathe pill)
    prof = [
        (0.0, 0.16),
        (0.46, 0.18),
        (0.54, 0.28),
        (0.55, 0.42),
        (0.55, 1.54),
        (0.52, 1.68),
        (0.45, 1.80),
        (0.33, 1.90),
        (0.18, 1.96),
        (0.0, 1.98),
    ]
    m.add_lathe(prof, 32, "24bfbc")
    # Reinforcing steel & gold collars
    for y, col in ((0.44, "234666"), (1.02, "ffc633"), (1.52, "234666")):
        m.add_torus(0.565, 0.055, col, pos=(0, y, 0), maj_s=32, min_s=12)
    # Front frosted level sight-glass housing
    m.add_rounded_box((0.26, 0.86, 0.16), 0.045, "192d49", pos=(0, 0.98, 0.55))
    m.add_rounded_box((0.14, 0.70, 0.08), 0.03, "93ecff", pos=(0, 0.98, 0.62))
    # Top valve neck + chunky red-orange handwheel
    m.add_cylinder(0.12, 0.10, 0.26, "4679a0", pos=(0, 2.06, 0), segs=20, bevel=0.02)
    m.add_torus(0.24, 0.048, "ff833b", pos=(0, 2.20, 0), maj_s=24, min_s=10)
    for k in range(3):
        ang = k * (math.tau / 3.0)
        m.add_rounded_box((0.44, 0.048, 0.048), 0.015, "ff833b", pos=(0, 2.20, 0), rot=(0, ang, 0))
    m.add_sphere(0.08, "ffc633", pos=(0, 2.21, 0), segs=16, rings=10)
    # Smooth curved cryo pipe loop
    pts = smooth_polyline([
        (0.50, 0.56, 0.0),
        (0.78, 0.56, 0.0),
        (0.80, 1.44, 0.0),
        (0.50, 1.44, 0.0),
    ])
    m.add_tube_curve(pts, 0.068, "e6f7fe", segs=14)
    return m


def build_orbit_thruster_pod() -> MeshBuilder:
    """Stage 3: Sculpted retro-sci-fi spacecraft thruster bell & armored cowl."""
    m = MeshBuilder("OrbitThrusterPod")
    # Armored rounded cowl facing +X (matching OrbitDock bridge nozzle orientation)
    m.add_rounded_box((0.78, 1.18, 0.92), 0.18, "303154", pos=(-0.10, 0.58, 0.0))
    # Top fuel cap dome & clean raised glowing aqua collar
    m.add_sphere(0.32, "797db4", pos=(-0.10, 1.22, 0.0), scale=(1.0, 0.68, 1.0), segs=24, rings=12)
    m.add_torus(0.32, 0.048, "56fbfd", pos=(-0.10, 1.22, 0.0), maj_s=28, min_s=10)
    # Swept coral-magenta cooling fins on top/bottom
    for sy in (-1.0, 1.0):
        m.add_rounded_box((0.46, 0.10, 0.30), 0.035, "ed4a96", pos=(-0.10, 0.58 + sy * 0.63, 0.0), rot=(0, 0, sy * 0.16))
    # Parabolic exhaust bell nozzle pointing along +X
    bell = [
        (0.001, -0.05),
        (0.28, 0.0),
        (0.22, 0.14),
        (0.32, 0.34),
        (0.42, 0.54),
        (0.36, 0.56),
        (0.26, 0.34),
        (0.16, 0.14),
        (0.001, 0.12),
    ]
    m.add_lathe(bell, 32, "ffb743", pos=(0.24, 0.58, 0.0), rot=(0, 0, -math.pi * 0.5))
    # Dark throat collar & bright glowing core ring
    m.add_torus(0.34, 0.055, "242041", pos=(0.44, 0.58, 0.0), rot=(0, 0, math.pi * 0.5), maj_s=28, min_s=10)
    m.add_sphere(0.18, "ff9958", pos=(0.42, 0.58, 0.0), scale=(0.6, 1.0, 1.0), segs=18, rings=10)
    # Twin side pressurized booster bottles
    for sz in (-0.50, 0.50):
        m.add_cylinder(0.145, 0.145, 0.62, "b3dcff", pos=(-0.08, 0.58, sz), rot=(0, 0, math.pi * 0.5), segs=18, bevel=0.05)
        m.add_torus(0.155, 0.03, "ffcd59", pos=(0.06, 0.58, sz), rot=(0, 0, math.pi * 0.5), maj_s=18, min_s=8)
    return m


def build_orbit_beacon_pylon() -> MeshBuilder:
    """Stage 3: Sleek spaceport docking guidance pylon with floating halo & beacon orb."""
    m = MeshBuilder("OrbitBeaconPylon")
    # Wide beveled base pedestal
    base_prof = [
        (0.0, 0.0),
        (0.68, 0.0),
        (0.64, 0.18),
        (0.42, 0.40),
        (0.26, 0.56),
        (0.18, 2.25),
        (0.24, 2.40),
        (0.0, 2.44),
    ]
    m.add_lathe(base_prof, 28, "555a8b")
    # Decorative gold & rose trim collars
    m.add_torus(0.56, 0.06, "303154", pos=(0, 0.24, 0), maj_s=28, min_s=10)
    m.add_torus(0.31, 0.045, "ff66be", pos=(0, 0.54, 0), maj_s=24, min_s=10)
    m.add_torus(0.21, 0.04, "ffcd59", pos=(0, 1.55, 0), maj_s=24, min_s=10)
    # Three sleek side buttress fins
    for k in range(3):
        ang = k * (math.tau / 3.0)
        m.add_rounded_box((0.12, 0.85, 0.36), 0.04, "b3dcff", pos=(math.cos(ang) * 0.34, 0.62, math.sin(ang) * 0.34), rot=(0, -ang + math.pi * 0.5, 0))
    # Tilted telemetry halo ring + floating aqua beacon sphere
    m.add_torus(0.54, 0.055, "ffcd59", pos=(0, 2.68, 0), rot=(0.35, 0.0, 0.20), maj_s=32, min_s=12)
    m.add_torus(0.38, 0.038, "ff66be", pos=(0, 2.68, 0), rot=(-0.45, 0.0, -0.25), maj_s=28, min_s=10)
    m.add_sphere(0.26, "56fbfd", pos=(0, 2.72, 0), segs=24, rings=14)
    return m


def build_encore_detergent_jug() -> MeshBuilder:
    """Stage 4: Oversized retro moon-laundry detergent jug & bubble cluster hero prop."""
    m = MeshBuilder("EncoreDetergentJug")
    # Plump pastel-pink rounded jug body (matching chunky Stage 1 container feel)
    jug_prof = [
        (0.0, 0.0),
        (0.45, 0.0),
        (0.54, 0.08),
        (0.58, 0.22),
        (0.58, 0.90),
        (0.54, 1.12),
        (0.43, 1.28),
        (0.27, 1.44),
        (0.18, 1.58),
        (0.0, 1.60),
    ]
    m.add_lathe(jug_prof, 32, "fd8cbc", scale=(1.12, 1.0, 0.86))
    # Cream wraparound label sleeve cleanly proud of jug surface (zero z-fighting!)
    band_prof = [
        (0.585, 0.33),
        (0.618, 0.36),
        (0.618, 0.86),
        (0.585, 0.89),
    ]
    m.add_lathe(band_prof, 32, "fff3df", scale=(1.12, 1.0, 0.86))
    # Cute sunny yellow dosing cap
    m.add_cylinder(0.23, 0.25, 0.30, "ffce4d", pos=(0, 1.72, 0), segs=26, bevel=0.055)
    m.add_torus(0.22, 0.038, "f46952", pos=(0, 1.56, 0), maj_s=24, min_s=10)
    # Silky-smooth curved ergonomic handle on +X side
    handle_pts = smooth_polyline([
        (0.42, 1.26, 0.0),
        (0.86, 1.26, 0.0),
        (0.96, 0.92, 0.0),
        (0.92, 0.42, 0.0),
        (0.54, 0.32, 0.0),
    ])
    m.add_tube_curve(handle_pts, 0.095, "f46952", segs=16)
    # Cute glossy aqua soap bubble cluster resting at the base & shoulder
    bubbles = [
        (-0.62, 0.22, 0.34, 0.23, "61cfc9"),
        (-0.36, 0.15, 0.52, 0.16, "a0f6ff"),
        (-0.74, 0.44, 0.16, 0.13, "fff3df"),
        (0.34, 1.38, 0.30, 0.14, "61cfc9"),
        (0.20, 1.52, 0.36, 0.09, "a0f6ff"),
    ]
    for bx, by, bz, br, bcol in bubbles:
        m.add_sphere(br, bcol, pos=(bx, by, bz), segs=18, rings=12)
    return m


def validate_glb(path: str) -> None:
    with open(path, "rb") as f:
        data = f.read()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    assert magic == b"glTF" and version == 2 and length == len(data), f"Bad header: {path}"
    jlen, jtype = struct.unpack_from("<I4s", data, 12)
    assert jtype == b"JSON"
    doc = json.loads(data[20 : 20 + jlen].decode("utf-8"))
    blen, btype = struct.unpack_from("<I4s", data, 20 + jlen)
    assert btype == b"BIN\x00" and blen == doc["buffers"][0]["byteLength"]
    # Verify finite positions & unit-length normals
    acc_pos = doc["accessors"][0]
    bv_pos = doc["bufferViews"][acc_pos["bufferView"]]
    bv_nrm = doc["bufferViews"][doc["accessors"][1]["bufferView"]]
    bin_start = 28 + jlen
    for i in range(acc_pos["count"]):
        px, py, pz = struct.unpack_from("<3f", data, bin_start + bv_pos["byteOffset"] + i * 12)
        nx, ny, nz = struct.unpack_from("<3f", data, bin_start + bv_nrm["byteOffset"] + i * 12)
        assert all(math.isfinite(x) for x in (px, py, pz, nx, ny, nz))
        assert 0.95 <= math.hypot(nx, ny, nz) <= 1.05


def render_contact_sheet(builders: List[MeshBuilder], out_png: str) -> None:
    """Software 3D cel-shaded preview contact sheet so we can visually inspect every GLB."""
    from PIL import Image, ImageDraw

    cell = 320
    im = Image.new("RGB", (cell * len(builders), cell), (36, 26, 52))
    dr = ImageDraw.Draw(im)

    def lin_to_srgb(c: float) -> int:
        c = max(0.0, min(1.0, c))
        s = c * 12.92 if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055
        return int(round(s * 255.0))

    light = v_norm((0.55, 0.72, 0.60))
    for idx, mb in enumerate(builders):
        ox = idx * cell
        # Bounds & scale
        xs = [p[0] for p in mb.positions]
        ys = [p[1] for p in mb.positions]
        zs = [p[2] for p in mb.positions]
        cx = (min(xs) + max(xs)) * 0.5
        cy = (min(ys) + max(ys)) * 0.5
        cz = (min(zs) + max(zs)) * 0.5
        span = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs), 0.1)
        scale = (cell * 0.68) / span

        # Rotate slightly for 3/4 hero view
        yaw, pitch = -0.52, 0.28
        tris_draw = []
        for t in range(0, len(mb.indices), 3):
            ia, ib, ic = mb.indices[t], mb.indices[t + 1], mb.indices[t + 2]
            pts = []
            z_sum = 0.0
            for k in (ia, ib, ic):
                p = mb.positions[k]
                q = rot_xyz((p[0] - cx, p[1] - cy, p[2] - cz), pitch, yaw, 0.0)
                sx = ox + cell * 0.5 + q[0] * scale
                sy = cell * 0.52 - q[1] * scale
                pts.append((sx, sy))
                z_sum += q[2]
            # Face normal in camera space
            pa, pb, pc = mb.positions[ia], mb.positions[ib], mb.positions[ic]
            fn = rot_xyz(v_norm(v_cross(v_sub(pb, pa), v_sub(pc, pa))), pitch, yaw, 0.0)
            if fn[2] < -0.15:
                continue
            ndotl = max(0.0, fn[0] * light[0] + fn[1] * light[1] + fn[2] * light[2])
            # 3-band cel shade matching cartoon_paint.gdshader
            band = 1.08 if ndotl > 0.58 else (0.86 if ndotl > 0.22 else 0.58)
            col = mb.colors[ia]
            rgb = (
                min(255, int(lin_to_srgb(col[0]) * band)),
                min(255, int(lin_to_srgb(col[1]) * band)),
                min(255, int(lin_to_srgb(col[2]) * band)),
            )
            tris_draw.append((z_sum / 3.0, pts, rgb))
        tris_draw.sort(key=lambda item: item[0])
        for _, pts, rgb in tris_draw:
            dr.polygon(pts, fill=rgb)
        dr.text((ox + 12, cell - 24), mb.name, fill=(255, 248, 229))

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    im.save(out_png)
    print("Saved 3D preview sheet:", out_png)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    specs = [
        ("frost_turbine.glb", build_frost_turbine(), 0.44),
        ("frost_cryo_pod.glb", build_frost_cryo_pod(), 0.40),
        ("orbit_thruster_pod.glb", build_orbit_thruster_pod(), 0.42),
        ("orbit_beacon_pylon.glb", build_orbit_beacon_pylon(), 0.38),
        ("encore_detergent_jug.glb", build_encore_detergent_jug(), 0.36),
    ]
    builders = []
    for fname, mb, rough in specs:
        out = os.path.join(OUT_DIR, fname)
        mb.export_glb(out, roughness=rough)
        validate_glb(out)
        builders.append(mb)

    preview_path = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/c7101ed5-c213-4cd7-a4cb-f9c67f804a2d/scratch/stage_props_preview.png"
    render_contact_sheet(builders, preview_path)


if __name__ == "__main__":
    main()
