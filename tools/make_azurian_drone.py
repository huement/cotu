#!/usr/bin/env python3
"""Builds the Azurian Drone rock monster from the Enraged Azurian model.

Reads  resources/Enemies/generated/azurian_pixel.glb  (never changed)
Writes resources/Enemies/azurian_drone/azurian_drone.glb

Same skeleton and same clips (Idle, Walk_Fight_Forward_inplace, Attack). The body gets bulked up and broken
into flat stone plates, boulders and crystals are fixed to the bones, and the skin is repainted as mossy
stone with glowing lime cracks and eyes.

Needs numpy and Pillow:  python3 tools/make_azurian_drone.py
"""
import io
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "resources/Enemies/generated/azurian_pixel.glb"
OUT = ROOT / "resources/Enemies/azurian_drone/azurian_drone.glb"

SEED = 7
TEX = 512  # the skin is the left TEX x TEX half of the picture, loose rock is the right half
PLATES = 150
CRACK = 0.010  # half width of a crack, in model units (the model is 1.85 tall)

STONE_DARK = np.array([58, 50, 46.0])
STONE_MID = np.array([112, 98, 86.0])
STONE_LIGHT = np.array([160, 143, 122.0])
MOSS = np.array([84, 112, 48.0])
GLOW = np.array([150, 255, 40.0])
GROOVE = np.array([30, 25, 24.0])

# How much fatter each part gets, measured out from its bone.
BULK = {
    "Spine02": 1.18, "Spine01": 1.22, "Spine": 1.22, "Hips": 1.12, "neck": 1.5,
    "LeftShoulder": 1.25, "RightShoulder": 1.25, "LeftArm": 1.45, "RightArm": 1.45,
    "LeftForeArm": 1.75, "RightForeArm": 1.75, "LeftHand": 1.35, "RightHand": 1.35,
    "LeftUpLeg": 1.15, "RightUpLeg": 1.15, "LeftLeg": 1.4, "RightLeg": 1.4,
    "LeftFoot": 1.25, "RightFoot": 1.25, "LeftToeBase": 1.25, "RightToeBase": 1.25,
}
NEXT_BONE = {
    "Hips": "Spine02", "Spine02": "Spine01", "Spine01": "Spine", "Spine": "neck", "neck": "Head",
    "LeftShoulder": "LeftArm", "LeftArm": "LeftForeArm", "LeftForeArm": "LeftHand",
    "RightShoulder": "RightArm", "RightArm": "RightForeArm", "RightForeArm": "RightHand",
    "LeftUpLeg": "LeftLeg", "LeftLeg": "LeftFoot", "LeftFoot": "LeftToeBase",
    "RightUpLeg": "RightLeg", "RightLeg": "RightFoot", "RightFoot": "RightToeBase",
}
# Boulders: bone, centre, radii. Left side only where mirrored (x > 0 is the monster's left).
BOULDERS_MIRRORED = [
    ("LeftArm", (0.27, 1.40, -0.05), (0.17, 0.13, 0.16)),
    ("LeftForeArm", (0.45, 0.93, -0.05), (0.10, 0.13, 0.10)),
    ("LeftHand", (0.57, 0.73, -0.01), (0.12, 0.14, 0.12)),
    ("LeftLeg", (0.18, 0.49, 0.07), (0.085, 0.09, 0.06)),
    ("LeftFoot", (0.22, 0.09, 0.02), (0.10, 0.09, 0.14)),
]
BOULDERS = [
    ("Spine", (0.0, 1.36, -0.17), (0.20, 0.16, 0.13)),
    ("Spine01", (0.05, 1.16, -0.17), (0.14, 0.11, 0.08)),
    ("Head", (0.0, 1.80, -0.02), (0.125, 0.07, 0.13)),
    ("Head", (0.0, 1.535, 0.075), (0.085, 0.045, 0.065)),
]
# Crystals: bone, foot of the crystal, direction, length, radius.
CRYSTALS = [
    ("Spine", (0.05, 1.42, -0.20), (0.15, 1.0, -0.7), 0.30, 0.042),
    ("Spine", (-0.07, 1.40, -0.22), (-0.35, 0.8, -0.8), 0.22, 0.034),
    ("Spine", (0.13, 1.36, -0.22), (0.6, 0.7, -0.8), 0.18, 0.028),
    ("LeftArm", (0.31, 1.46, -0.07), (0.6, 1.0, -0.15), 0.22, 0.034),
    ("LeftArm", (0.26, 1.48, -0.12), (0.1, 1.0, -0.5), 0.15, 0.026),
    ("RightArm", (-0.33, 1.45, -0.04), (-0.9, 0.9, 0.0), 0.16, 0.030),
    ("RightForeArm", (-0.50, 0.95, -0.09), (-0.9, 0.5, -0.5), 0.15, 0.024),
]

rng = np.random.default_rng(SEED)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


# --- Reading ---------------------------------------------------------------------------------------
blob = SRC.read_bytes()
json_len = struct.unpack("<I", blob[12:16])[0]
doc = json.loads(blob[20:20 + json_len])
data = blob[28 + json_len:]
TYPES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
DTYPES = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}


def view_bytes(i):
    v = doc["bufferViews"][i]
    start = v.get("byteOffset", 0)
    return data[start:start + v["byteLength"]]


def read(i):
    a = doc["accessors"][i]
    n = TYPES[a["type"]]
    arr = np.frombuffer(view_bytes(a["bufferView"]), DTYPES[a["componentType"]], a["count"] * n, a.get("byteOffset", 0))
    return arr.reshape(-1, n) if n > 1 else arr


prim = doc["meshes"][0]["primitives"][0]
attrs = prim["attributes"]
pos = read(attrs["POSITION"]).astype(float)
nrm = read(attrs["NORMAL"]).astype(float)
uv = read(attrs["TEXCOORD_0"]).astype(float)
joints = read(attrs["JOINTS_0"]).astype(int)
weights = read(attrs["WEIGHTS_0"]).astype(float)
tris = read(prim["indices"]).astype(int).reshape(-1, 3)
skin = doc["skins"][0]
bones = [doc["nodes"][n]["name"] for n in skin["joints"]]
inv_bind = read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
joint_pos = {b: np.linalg.inv(m)[:3, 3] for b, m in zip(bones, inv_bind)}
bone_w = np.zeros((len(pos), len(bones)))
for k in range(4):
    np.add.at(bone_w, (np.arange(len(pos)), joints[:, k]), weights[:, k])

# --- Stone plates: cells over the body, kept apart per limb --------------------------------------------
LIMBS = [("Head", "head_end", "headfront", "neck"), ("Hips", "Spine", "Spine01", "Spine02"),
         ("LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"), ("RightShoulder", "RightArm", "RightForeArm", "RightHand"),
         ("LeftUpLeg", "LeftLeg", "LeftFoot", "LeftToeBase"), ("RightUpLeg", "RightLeg", "RightFoot", "RightToeBase")]
limb_w = np.stack([bone_w[:, [bones.index(b) for b in limb]].sum(1) for limb in LIMBS], 1)
feat = np.concatenate([pos, nrm * 0.05, limb_w * 0.12], 1)

seeds = [int(rng.integers(len(pos)))]
gap = np.full(len(pos), np.inf)
for _ in range(PLATES - 1):
    gap = np.minimum(gap, np.linalg.norm(feat - feat[seeds[-1]], axis=1))
    # Farthest point, loosened so the plates come out in different sizes.
    seeds.append(int(rng.choice(np.argsort(gap)[-400:])))
seed_feat = feat[seeds]
# A small weight per plate also varies the sizes.
seed_bias = rng.uniform(-0.012, 0.012, PLATES)


def cells(f):
    near = np.empty(len(f), int)
    edge = np.empty(len(f))
    for s in range(0, len(f), 20000):
        d = np.linalg.norm(f[s:s + 20000, None] - seed_feat[None], axis=2) + seed_bias
        two = np.argpartition(d, 1, axis=1)[:, :2]
        dd = np.take_along_axis(d, two, 1)
        order = dd.argsort(1)
        two = np.take_along_axis(two, order, 1)
        dd = np.take_along_axis(dd, order, 1)
        near[s:s + 20000] = two[:, 0]
        edge[s:s + 20000] = (dd[:, 1] - dd[:, 0]) * 0.5
    return near, edge


# --- Eyes: the most saturated blue spots on the front of the head ------------------------------------------
old_skin = np.asarray(Image.open(io.BytesIO(view_bytes(doc["images"][1]["bufferView"]))).convert("RGB")).astype(float)


def eye_centres():
    px = np.clip((uv * TEX).astype(int), 0, TEX - 1)
    c = old_skin[px[:, 1], px[:, 0]]
    blue = (c[:, 2] - c[:, 0] > 95) & (limb_w[:, 0] > 0.9) & (pos[:, 2] > 0.04) & (np.abs(pos[:, 0]) < 0.09)
    out = []
    for side in (1, -1):
        p = pos[blue & (pos[:, 0] * side > 0.01)]
        out.append(np.median(p, 0))
    return out


eyes = eye_centres()

# --- Shape -------------------------------------------------------------------------------------------------
shape = pos.copy()
for bone, k in BULK.items():
    a = joint_pos[bone]
    axis = unit(joint_pos[NEXT_BONE[bone]] - a) if bone in NEXT_BONE else None
    rel = pos - a
    out = rel - (rel @ axis)[:, None] * axis if axis is not None else rel
    shape += bone_w[:, [bones.index(bone)]] * out * (k - 1.0)
# Sink the head between the shoulders.
shape[:, 1] -= 0.035 * bone_w[:, [bones.index(b) for b in ("Head", "head_end", "headfront")]].sum(1)

cell, edge = cells(feat)
flat = shape.copy()
for c in range(PLATES):
    m = cell == c
    if m.sum() < 4:
        continue
    n = unit(nrm[m].mean(0))
    mid = shape[m].mean(0)
    flat[m] -= ((shape[m] - mid) @ n)[:, None] * n * 0.7
    flat[m] += n * rng.uniform(-0.006, 0.014)
eye_d = np.min([np.linalg.norm(pos - e, axis=1) for e in eyes], 0)
keep = np.clip((eye_d - 0.03) / 0.03, 0, 1)[:, None]  # leave the eye sockets alone
shape = shape + (flat - shape) * keep
shape -= nrm * (np.clip(1 - edge / (CRACK * 1.6), 0, 1) * 0.014)[:, None] * keep
shape[:, 1] = np.maximum(shape[:, 1], 0.0)

# --- Paint --------------------------------------------------------------------------------------------------
tex_feat = np.zeros((TEX, TEX, feat.shape[1]))
filled = np.zeros((TEX, TEX), bool)
corner = uv[tris] * TEX - 0.5
for t, c in enumerate(corner):
    lo = np.maximum(np.floor(c.min(0)).astype(int), 0)
    hi = np.minimum(np.ceil(c.max(0)).astype(int), TEX - 1)
    if (hi < lo).any():
        continue
    x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
    e1, e2 = c[1] - c[0], c[2] - c[0]
    det = e1[0] * e2[1] - e1[1] * e2[0]
    if abs(det) < 1e-9:
        continue
    dx, dy = x - c[0, 0], y - c[0, 1]
    b1 = (dx * e2[1] - dy * e2[0]) / det
    b2 = (dy * e1[0] - dx * e1[1]) / det
    b = np.stack([1 - b1 - b2, b1, b2], -1)
    ok = b.min(-1) > -0.35  # a little past the edge, so thin triangles are not missed
    ok &= ~filled[y, x] | (b.min(-1) >= 0)
    b = np.clip(b, 0, 1)
    b /= b.sum(-1, keepdims=True)
    tex_feat[y[ok], x[ok]] = b[ok] @ feat[tris[t]]
    filled[y[ok], x[ok]] = True
for _ in range(6):  # bleed into the gaps between UV islands
    for ax, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
        near_f, near_v = np.roll(filled, step, ax), np.roll(tex_feat, step, ax)
        take = near_f & ~filled
        tex_feat[take] = near_v[take]
        filled |= take

noise_dirs = rng.normal(size=(18, 3)) * np.repeat([9.0, 22.0, 60.0], 6)[:, None]
noise_phase = rng.uniform(0, 6.28, 18)


def noise(p):
    return (np.sin(p @ noise_dirs.T + noise_phase) * np.repeat([0.5, 0.35, 0.25], 6)).sum(-1) / 2.7


def stone(p, up, tone):
    """Mossy stone. Quantised to a few shades so it stays pixel art."""
    v = np.clip(0.5 + noise(p) * 0.75 + tone, 0, 1)
    v = (np.round(v * 5) / 5)[..., None]
    c = np.where(v < 0.5, STONE_DARK + (STONE_MID - STONE_DARK) * v * 2, STONE_MID + (STONE_LIGHT - STONE_MID) * (v * 2 - 1))
    mossy = (up * 0.6 + noise(p[..., [2, 0, 1]] * 0.8) > 0.62)[..., None]
    return np.where(mossy, MOSS * (0.65 + 0.6 * v), c)


tf = tex_feat.reshape(-1, feat.shape[1])
t_pos, t_nrm = tf[:, :3], tf[:, 3:6] / 0.05
t_cell, t_edge = cells(tf)
plate_tone = rng.uniform(-0.22, 0.22, PLATES)
skin_rgb = stone(t_pos, t_nrm[:, 1], plate_tone[t_cell])
crack = t_edge < CRACK * 0.55
skin_rgb[t_edge < CRACK] *= 0.55
skin_rgb[crack] = GROOVE
glow = np.zeros_like(skin_rgb)
# Only some cracks glow: the ones near the chest, arms and brow, broken up by noise.
heart = np.array([0.0, 1.22, 0.10])
reach = np.minimum(np.linalg.norm(t_pos - heart, axis=1) / 0.34, 1.0)
lit = crack & (noise(t_pos * 0.5 + 3.0) - reach * 0.75 > -0.45) & (tf[:, 6] < 0.06)  # tf[:, 6] is the head: only its eyes glow
skin_rgb[lit] = GLOW * 0.25
glow[lit] = GLOW * 0.85
t_eye = np.min([np.linalg.norm((t_pos - e) * [1.0, 1.35, 0.7], axis=1) for e in eyes], 0)
socket = (t_eye < 0.044) & (t_pos[:, 2] > 0.03)
skin_rgb[socket] = GROOVE
glow[socket] = 0
eye = (t_eye < 0.028) & (t_pos[:, 2] > 0.03)
skin_rgb[eye] = GLOW * 0.25
glow[eye] = GLOW

# Right half: loose rock on top, crystal at the bottom.
gx, gy = np.meshgrid(np.arange(TEX), np.arange(TEX))
rock_p = np.stack([gx / 300.0, gy / 300.0, np.zeros_like(gx)], -1)
rock_rgb = stone(rock_p, np.full(gx.shape, 0.15), 0.0)
CRYSTAL_Y = 448
ramp = (np.round(np.linspace(0, 1, TEX) * 6) / 6)[None, :, None]
crystal = np.broadcast_to(np.array([70, 130, 30.0]) + (np.array([225, 255, 140.0]) - [70, 130, 30]) * ramp, (TEX - CRYSTAL_Y, TEX, 3))
rock_rgb[CRYSTAL_Y:] = crystal
rock_glow = np.zeros_like(rock_rgb)
rock_glow[CRYSTAL_Y:] = crystal * 0.45


def png(left, right):
    img = np.concatenate([left.reshape(TEX, TEX, 3), right], 1)
    buf = io.BytesIO()
    Image.fromarray(np.clip(img, 0, 255).astype("u1")).save(buf, "PNG", optimize=True)
    return buf.getvalue()


# --- Triangles, one normal each so the stone looks chipped ---------------------------------------------------
out_p, out_n, out_uv, out_j, out_w = [], [], [], [], []


def add(p, t_uv, j, w):
    n = unit(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]))
    out_p.append(p.reshape(-1, 3))
    out_n.append(np.repeat(n, 3, 0))
    out_uv.append(t_uv.reshape(-1, 2))
    out_j.append(j)
    out_w.append(w)


body = shape[tris]
big = np.linalg.norm(np.cross(body[:, 1] - body[:, 0], body[:, 2] - body[:, 0]), axis=1) > 1e-9
body_tris = tris[big]
# Body: blend each face normal with its plate, so a plate reads as one face instead of tiny ones.
smooth = np.zeros_like(shape)
face_n = np.cross(body[big][:, 1] - body[big][:, 0], body[big][:, 2] - body[big][:, 0])
key = np.unique(np.concatenate([np.round(pos, 5), cell[:, None]], 1), axis=0, return_inverse=True)[1].ravel()
acc = np.zeros((key.max() + 1, 3))
for k in range(3):
    np.add.at(acc, key[body_tris[:, k]], face_n)
smooth = unit(acc[key])
used, first = np.unique(body_tris.ravel(), return_inverse=True)
body_index = first
body_verts = (shape[used], smooth[used], uv[used] * [0.5, 1.0], joints[used], weights[used])


def rigid(count, bone):
    j = np.zeros((count, 4), int)
    j[:, 0] = bones.index(bone)
    w = np.zeros((count, 4))
    w[:, 0] = 1.0
    return j, w


def icosphere():
    g = (1 + 5 ** 0.5) / 2
    v = unit(np.array([(-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g),
                       (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1)], float))
    f = np.array([(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
                  (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)])
    t = v[f]
    a, b, c = t[:, 0], t[:, 1], t[:, 2]
    ab, bc, ca = unit(a + b), unit(b + c), unit(c + a)
    return np.concatenate([np.stack(x, 1) for x in ((a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca))])


SPHERE = icosphere()


def boulder(bone, centre, radii):
    # Cut a ball with random planes: flat chipped sides instead of a lumpy ball.
    p = SPHERE.copy()
    for d in unit(rng.normal(size=(11, 3))):
        depth = p @ d
        cut = rng.uniform(0.62, 0.85)
        p -= np.maximum(depth - cut, 0)[..., None] * d
    p = p * 1.12 * radii + centre
    n = np.abs(np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]))
    drop = n.argmax(1)
    planar = np.stack([p[i][:, [k for k in range(3) if k != drop[i]]] for i in range(len(p))])
    start = rng.uniform(0, [TEX - 130, CRYSTAL_Y - 130])
    t_px = (planar - planar.reshape(-1, 2).min(0)) * 300 + start
    t_px = np.minimum(t_px, [TEX - 2, CRYSTAL_Y - 3])
    add(p, (t_px / TEX + [1.0, 0.0]) * [0.5, 1.0], *rigid(len(p) * 3, bone))


def crystal_spike(bone, foot, direction, length, radius):
    d = unit(np.array(direction, float))
    side = unit(np.cross(d, [0.3, 0.1, 1.0]))
    up = np.cross(d, side)
    ang = np.arange(5) * 2 * np.pi / 5
    ring = np.cos(ang)[:, None] * side + np.sin(ang)[:, None] * up
    low = np.array(foot) - d * 0.05 + ring * radius * 0.8
    mid = np.array(foot) + d * length * 0.62 + ring * radius
    tip = np.array(foot) + d * length + side * radius * 0.3
    faces, shade = [], []
    for i in range(5):
        k = (i + 1) % 5
        faces += [(low[i], low[k], mid[k]), (low[i], mid[k], mid[i]), (mid[i], mid[k], tip)]
        s = (0.15, 0.55, 0.3, 0.75, 0.45)[i]
        shade += [s, s, min(s + 0.25, 0.95)]
    p = np.array(faces)
    t_uv = np.zeros((len(p), 3, 2))
    t_uv[..., 0] = 0.5 + 0.5 * np.array(shade)[:, None]
    t_uv[..., 1] = (CRYSTAL_Y + 32) / TEX
    add(p, t_uv, *rigid(len(p) * 3, bone))


for bone, c, r in BOULDERS_MIRRORED:
    boulder(bone, np.array(c), np.array(r))
    boulder(bone.replace("Left", "Right"), np.array(c) * [-1, 1, 1], np.array(r) * rng.uniform(0.88, 1.05))
for bone, c, r in BOULDERS:
    boulder(bone, np.array(c), np.array(r))
for args in CRYSTALS:
    crystal_spike(*args)

extra = [np.concatenate(x) for x in (out_p, out_n, out_uv, out_j, out_w)]
final = [np.concatenate([a, b]) for a, b in zip(body_verts, extra)]
index = np.concatenate([body_index, np.arange(len(extra[0])) + len(body_verts[0])])

# --- Writing ------------------------------------------------------------------------------------------------
views, accessors, chunks = [], [], []
offset = 0


def push(raw, target=None):
    global offset
    v = {"buffer": 0, "byteOffset": offset, "byteLength": len(raw)}
    if target:
        v["target"] = target
    raw += b"\0" * (-len(raw) % 4)
    chunks.append(raw)
    offset += len(raw)
    views.append(v)
    return len(views) - 1


def accessor(arr, comp, kind, target=None, bounds=False):
    arr = np.ascontiguousarray(arr.astype(DTYPES[comp]))
    a = {"bufferView": push(arr.tobytes(), target), "componentType": comp, "count": len(arr), "type": kind}
    if bounds:
        a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
    accessors.append(a)
    return len(accessors) - 1


def carry(i):  # copy an accessor of the source file unchanged
    a = dict(doc["accessors"][i])
    size = a["count"] * TYPES[a["type"]] * np.dtype(DTYPES[a["componentType"]]).itemsize
    start = a.pop("byteOffset", 0)
    a["bufferView"] = push(view_bytes(a["bufferView"])[start:start + size])
    accessors.append(a)
    return len(accessors) - 1


new_prim = {"attributes": {
    "POSITION": accessor(final[0], 5126, "VEC3", 34962, True),
    "NORMAL": accessor(final[1], 5126, "VEC3", 34962),
    "TEXCOORD_0": accessor(final[2], 5126, "VEC2", 34962),
    "JOINTS_0": accessor(final[3], 5121, "VEC4", 34962),
    "WEIGHTS_0": accessor(final[4], 5126, "VEC4", 34962)},
    "indices": accessor(index, 5125, "SCALAR", 34963), "material": 0}
skin["inverseBindMatrices"] = carry(skin["inverseBindMatrices"])
for anim in doc["animations"]:
    for s in anim["samplers"]:
        s["input"], s["output"] = carry(s["input"]), carry(s["output"])
doc["images"] = [
    {"name": "azurian_drone_color", "mimeType": "image/png", "bufferView": push(png(skin_rgb, rock_rgb))},
    {"name": "azurian_drone_glow", "mimeType": "image/png", "bufferView": push(png(glow, rock_glow))}]
doc["textures"] = [{"sampler": 0, "source": 0}, {"sampler": 0, "source": 1}]
doc["materials"] = [{"name": "azurian_drone", "doubleSided": True, "emissiveFactor": [1, 1, 1], "emissiveTexture": {"index": 1},
                     "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 1.0}}]
doc["meshes"] = [{"name": "azurian_drone", "primitives": [new_prim]}]
doc["accessors"], doc["bufferViews"], doc["buffers"] = accessors, views, [{"byteLength": offset}]
head = json.dumps(doc, separators=(",", ":")).encode()
head += b" " * (-len(head) % 4)
body_bytes = b"".join(chunks)
OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body_bytes)) + struct.pack("<I4s", len(head), b"JSON") + head
                + struct.pack("<I4s", len(body_bytes), b"BIN\0") + body_bytes)
print(f"{OUT.relative_to(ROOT)}: {len(final[0])} vertices, {len(index) // 3} triangles, {OUT.stat().st_size // 1024} KB, eyes at {np.round(eyes, 3).tolist()}")
