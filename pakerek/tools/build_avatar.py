"""Rebuild the rigged athletic avatar. Requires NumPy, SciPy and Pillow."""

import argparse
import io
import json
import math
import re
import urllib.request
import zipfile
from collections import defaultdict
from functools import partial
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter, ImageOps
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

from avatar_gltf import Glb
from avatar_shapes import anatomical_keys, neighbours, refine_surface


MH = "https://raw.githubusercontent.com/makehumancommunity/makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/"
MP = "https://raw.githubusercontent.com/makehumancommunity/mpfb2/d9648f3257a0b9712281d466245f30d656250154/src/mpfb/data/"
PACK = "https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip"
ETHNIC_BASES = ("african", "asian", "caucasian")
GENDERS = ("male", "female")
MACROS = ("averagemuscle-minweight", "averagemuscle-maxweight",
          "maxmuscle-averageweight", "minmuscle-averageweight")


def fetch_sources(cache):
    cache.mkdir(parents=True, exist_ok=True)
    sources = {"base.obj": MP + "3dobjs/base.obj",
               "rig.json": MP + "rigs/standard/rig.game_engine.json",
               "weights.json": MP + "rigs/standard/weights.game_engine.json",
               "eyes.obj": MH + "eyes/low-poly/low-poly.obj",
               "eyes.mhclo": MH + "eyes/low-poly/low-poly.mhclo"}
    targets = [f"macrodetails/{base}-{sex}-young" for sex in GENDERS for base in ETHNIC_BASES]
    targets += [f"macrodetails/universal-{sex}-young-{macro}" for sex in GENDERS for macro in MACROS]
    targets += ["torso/torso-muscle-pectoral-incr", "torso/torso-muscle-dorsi-incr",
                "head/head-fat-incr", "neck/neck-double-incr", "buttocks/buttocks-volume-incr",
                "stomach/stomach-tone-decr"]
    targets += [f"measure/measure-{part}-circ-incr" for part in ("waist", "bust", "hips")]
    targets += [f"armslegs/{side}-{part}-incr" for side in ("l", "r") for part in
                ("upperarm-muscle", "upperarm-shoulder-muscle", "upperleg-muscle", "lowerleg-muscle",
                 "upperleg-fat", "lowerleg-fat", "upperarm-fat", "lowerarm-fat")]
    sources.update({t.split("/")[-1] + ".target": MH + "targets/" + t + ".target" for t in targets})
    for name, url in sources.items():
        if not (cache / name).is_file():
            urllib.request.urlretrieve(url, cache / name)

    folders = ("hair/short01", "eyebrows/eyebrow001", "clothes/shoes05")
    needed = ["eyes/materials/grey_eye.png"] + [
        f"skins/young_caucasian_{sex}/young_lightskinned_{sex}_diffuse.png" for sex in GENDERS]
    for folder in folders:
        stem = folder.split("/")[-1]
        needed.extend(f"{folder}/{stem}.{ext}" for ext in ("obj", "mhclo"))
        needed.append(f"{folder}/{stem}{'' if stem == 'eyebrow001' else '_diffuse'}.png")
    missing = [name for name in needed if not (cache / "pack" / name).is_file()]
    if missing:
        archive = cache / "makehuman_system_assets_cc0.zip"
        if not archive.is_file():
            urllib.request.urlretrieve(PACK, archive)
        with zipfile.ZipFile(archive) as source:
            for name in missing:
                target = cache / "pack" / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(source.read(name))


class Obj:
    def __init__(self, path):
        points, texcoords, triangles, uv_triangles, labels = [], [], [], [], []
        self.members = defaultdict(set)
        group = "mesh"
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            fields = line.split()
            if not fields:
                continue
            if fields[0] == "v":
                points.append([float(x) for x in fields[1:4]])
            elif fields[0] == "vt":
                u, v = map(float, fields[1:3])
                texcoords.append((u, 1 - v))
            elif fields[0] == "g":
                group = fields[1]
            elif fields[0] == "f":
                corners = [tuple(int(k) - 1 for k in token.split("/")[:2]) for token in fields[1:]]
                self.members[group].update(c[0] for c in corners)
                for i in range(1, len(corners) - 1):
                    tri = (corners[0], corners[i], corners[i + 1])
                    triangles.append([c[0] for c in tri])
                    uv_triangles.append([c[1] for c in tri])
                    labels.append(group)
        self.points = np.asarray(points, dtype=float)
        self.uv = np.asarray(texcoords, dtype=float)
        self.tri = np.asarray(triangles)
        self.tex_tri = np.asarray(uv_triangles)
        self.groups = np.asarray(labels)


def target(cache, name, count):
    rows = np.loadtxt(cache / (name + ".target"), ndmin=2)
    delta = np.zeros((count, 3))
    delta[rows[:, 0].astype(int)] = rows[:, 1:] * .1
    return delta


def normalized(rows):
    return rows / np.maximum(np.linalg.norm(rows, axis=1, keepdims=True), 1e-14)


def smooth_normals(points, triangles):
    corners = points[triangles]
    area = np.cross(corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0])
    total = np.zeros_like(points)
    for column in triangles.T:
        np.add.at(total, column, area)
    return normalized(total)


def sstep(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def patch(x, y, cx, cy, rx, ry):
    return np.maximum(1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2, 0) ** 2


def build_rig(cache, obj, points):
    definitions = json.loads((cache / "rig.json").read_text())
    names = []

    def visit(name):
        names.append(name)
        for child, bone in definitions.items():
            if bone["parent"] == name:
                visit(child)

    visit("Root")
    parents = np.array([names.index(definitions[n]["parent"]) if n != "Root" else -1 for n in names])
    centers = np.array([points[list(obj.members[definitions[n]["head"]["cube_name"]])].mean(0) for n in names])
    centers[0] = 0
    weights = np.zeros((len(points), len(names)))
    for bone, items in json.loads((cache / "weights.json").read_text())["weights"].items():
        if items and bone in names:
            rows = np.asarray(items)
            weights[rows[:, 0].astype(int), names.index(bone)] = rows[:, 1]
    body = np.array(sorted(obj.members["body"]))
    assert np.min(weights[body].sum(axis=1)) > .90
    weights /= np.maximum(weights.sum(axis=1, keepdims=True), 1e-12)
    return names, parents, centers, weights


def fitted_proxy(path, reference, floor):
    rows, mask, scale = [], set(), np.ones(3)
    section = ""
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        fields = line.split()
        if not fields or line.lstrip().startswith("#"):
            continue
        if fields[0] in ("x_scale", "y_scale", "z_scale"):
            axis = "xyz".index(fields[0][0])
            i, j = map(int, fields[1:3])
            scale[axis] = abs(reference[i, axis] - reference[j, axis]) / float(fields[3])
        elif fields[0] in ("verts", "delete_verts"):
            section = fields[0]
        elif section == "verts" and fields[0].isdigit():
            if len(fields) == 1:
                rows.append(reference[int(fields[0])])
            else:
                ids = np.asarray(fields[:3], dtype=int)
                weights = np.asarray(fields[3:6], dtype=float)
                rows.append(weights @ reference[ids] + np.asarray(fields[6:9], dtype=float) * scale)
        elif section == "delete_verts" and fields[0].isdigit():
            for a, b in re.findall(r"(\d+)(?:\s*-\s*(\d+))?", line):
                mask.update(range(int(a), int(b or a) + 1))
    return np.asarray(rows) * .1 - floor, mask


def relax_forearms(points, keys, names, centers, weights):
    # Bake a relaxed A-pose into the bind geometry and refit the descendant joint pivots.
    rest = centers.copy()
    original = points.copy()
    for sign, side in ((1, "l"), (-1, "r")):
        elbow = names.index("lowerarm_" + side)
        wrist = names.index("hand_" + side)
        offset = rest[wrist] - rest[elbow]
        direction = np.array([.56 * sign, -.81, .155])
        direction /= np.linalg.norm(direction)
        rotation, _ = Rotation.align_vectors([direction], [offset / np.linalg.norm(offset)])
        children = [i for i, n in enumerate(names) if n.endswith("_" + side) and
                    (n.startswith(("hand", "lowerarm", "index", "middle", "ring", "pinky", "thumb")))]
        influence = weights[:, children].sum(axis=1, keepdims=True)
        local = original - rest[elbow]
        points += influence * (rotation.apply(local) - local)
        for delta in keys.values():
            delta += influence * (rotation.apply(delta) - delta)
        centers[children] = rest[elbow] + rotation.apply(rest[children] - rest[elbow])


def fit_joint_weights(points, source, names, centers):
    """Keep enough edge loops in each rotation gradient, including on the inside of a bend."""
    x, y = points[:, 0], points[:, 1]
    weights = source.copy()
    left = sstep(-.065, .065, x)
    for joint, parent, radius, span in (("calf", "thigh", .145, .34), ("thigh", "pelvis", .17, .295)):
        height = centers[names.index(joint + "_l"), 1]
        lower = 1 - sstep(-radius, radius, y - height)
        region = (1 - sstep(radius, radius + .052, abs(y - height))) * (1 - sstep(span, span + .04, abs(x)))
        bend = np.zeros_like(weights)
        for side, share in (("_l", left), ("_r", 1 - left)):
            bend[:, names.index(joint + side)] = lower * share
            if parent != "pelvis":
                bend[:, names.index(parent + side)] = (1 - lower) * share
        if parent == "pelvis":
            bend[:, names.index("pelvis")] = 1 - lower
        weights += region[:, None] * (bend - weights)

    shoulder = centers[names.index("upperarm_l")]
    mirrored = points.copy()
    mirrored[:, 0] = abs(x)
    region = 1 - sstep(.10, .19, np.linalg.norm(mirrored - shoulder, axis=1))
    # Do not let UV splits and closely spaced cuff vertices skew the smoothing.
    _, unique = np.unique(points.round(7), axis=0, return_index=True)
    tree = cKDTree(points[unique])
    sigma = .048
    active = np.flatnonzero(region)
    for i, neighbors in zip(active, tree.query_ball_point(points[active], 3 * sigma)):
        ids = unique[neighbors]
        distance_squared = np.sum((points[ids] - points[i]) ** 2, axis=1)
        kernel = np.exp(-distance_squared / (2 * sigma ** 2))
        mean = kernel @ source[ids] / kernel.sum()
        weights[i] += region[i] * (mean - weights[i])

    # Spread lumbar flexion across the waist even when both abdominal keys are at maximum.
    pelvis_height = centers[names.index("thigh_l"), 1]
    torso_y = y - pelvis_height
    lo, mid, hi = (sstep(a, b, torso_y) for a, b in ((-.014, .26), (.075, .35), (.17, .425)))
    lumbar = np.zeros_like(weights)
    for bone, fraction in zip(("pelvis", "spine_01", "spine_02", "spine_03"), (1 - lo, lo - mid, mid - hi, hi)):
        lumbar[:, names.index(bone)] = fraction
    region = sstep(.015, .148, torso_y) * (1 - sstep(.29, .385, torso_y)) * (1 - sstep(.172, .215, abs(x)))
    weights += region[:, None] * (lumbar - weights)
    return weights


def clothing_fields(points, arms, along, centers, names):
    x, y, z = points.T
    shoulder, hip, knee = [centers[names.index(bone + "_l"), 1] for bone in ("upperarm", "thigh", "calf")]
    sleeve = .14 * (1 - arms) + ((.51 - along) * .25) * arms
    neckline = shoulder + .092 - .041 * sstep(.020, .114, z)
    hem = hip + .018 + .01 * np.minimum(1, np.abs(x) / .185)
    shirt = np.minimum.reduce((neckline - y, y - hem, sleeve))
    shorts = np.minimum.reduce((y - (knee + .24 * (hip - knee)), hem + .014 - y, .15 * (1 - 2 * arms)))
    # The sports bra is a subset of the jersey, with continuous straps, armholes and underband.
    strap = np.abs(x) / max(centers[names.index("upperarm_l"), 0], .01)
    bra_top = shoulder + .069 - .111 * np.exp(-(strap / .49) ** 2)
    bra_width = .97 - .32 * sstep(shoulder - .11, shoulder + .055, y)
    bra = np.minimum.reduce((y - (hip + .55 * (shoulder - hip)), bra_top - y,
                             (bra_width - strap) * .18, .10 * (1 - 2 * arms)))
    return shirt, shorts, bra


def settle_lips(points, triangles):
    graph = neighbours(points, triangles)
    center = points[513]
    x, y, z = (points - center).T
    region = patch(x, y, 0, 0, .041, .023) * sstep(-.032, -.012, z)
    for _ in range(5):
        points += .55 * region[:, None] * (graph @ points - points)


def clip_polygon(poly, field):
    positive, negative = [], []
    for i, corner in enumerate(poly):
        previous = poly[i - 1]
        a, b = field @ previous, field @ corner
        if (a < 0 < b) or (b < 0 < a):
            cut = previous + a / (a - b) * (corner - previous)
            positive.append(cut)
            negative.append(cut)
        if b >= 0:
            positive.append(corner)
        if b <= 0:
            negative.append(corner)
    return positive, negative


def split_surface(tri, tex_tri, fields, skin_material):
    """Clip only at a material boundary. Preserve welded positions and UV seams by interpolation."""
    cache, ids, blends, tex_ids = {}, [], [], []
    groups = defaultdict(list)
    basis = np.eye(3)
    for face, face_uv in zip(tri, tex_tri):
        def emit(poly, material):
            corners = []
            for mix in poly:
                key = tuple(sorted((int(v), int(uv), round(float(w), 9))
                                   for v, uv, w in zip(face, face_uv, mix) if w > 1e-9))
                if key not in cache:
                    cache[key] = len(ids)
                    ids.append(face)
                    blends.append(mix)
                    tex_ids.append(face_uv)
                corners.append(cache[key])
            for j in range(1, len(corners) - 1):
                group = (corners[0], corners[j], corners[j + 1])
                if len(set(group)) == 3:
                    groups[material].append(group)

        polygon = list(basis)
        for field, material in fields:
            values = field[face]
            if values.max() <= 0:
                continue
            if values.min() >= 0:
                emit(polygon, material)
                polygon = []
                break
            inside, polygon = clip_polygon(polygon, values)
            emit(inside, material)
            if len(polygon) < 3:
                break
        if len(polygon) >= 3:
            emit(polygon, skin_material)
    return np.array(ids), np.array(tex_ids), np.array(blends), groups


def texture(path, size, *, alpha=False, grey=False):
    with Image.open(path) as source:
        image = source.convert("RGBA" if alpha else "RGB")
        image.thumbnail((size, size), Image.Resampling.LANCZOS)
        if grey:
            image = ImageOps.grayscale(image).convert("RGB")

        out = io.BytesIO()
        image.save(out, "PNG" if alpha else "JPEG", quality=93, optimize=True)
        return out.getvalue(), "image/png" if alpha else "image/jpeg"


def skin_detail(path):
    # Tangent-space microrelief from high-frequency albedo only. Broad baked lighting is discarded.
    with Image.open(path) as source:
        grey = source.convert("L").resize((1024, 1024), Image.Resampling.LANCZOS)
    detail = np.asarray(grey, dtype=float) - np.asarray(grey.filter(ImageFilter.GaussianBlur(2.2)), dtype=float)
    dy, dx = np.gradient(detail)
    xy = np.clip(np.stack((-dx, dy), axis=-1) / 30, -.48, .48)
    normal = np.dstack((xy, np.ones(grey.size)))
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    stream = io.BytesIO()
    Image.fromarray(np.uint8(np.round((normal + 1) * 127.5))).save(stream, "PNG", optimize=True)
    return stream.getvalue(), "image/png"


def knit_texture():
    v, u = np.indices((512, 512))
    weave = 240 + 5 * np.cos(u * np.pi / 2) * np.cos((v + (u // 2) % 2) * np.pi / 3)
    out = io.BytesIO()
    Image.fromarray(weave.astype("uint8")).convert("RGB").save(out, "PNG", optimize=True)
    return out.getvalue(), "image/png"


def surface_mesh(glb, obj, poses, weights, mat, name):
    vertex, texture_index = obj.tri.reshape(-1), obj.tex_tri.reshape(-1)
    pairs, inverse = np.unique(np.column_stack((vertex, texture_index)), axis=0, return_inverse=True)
    normals = smooth_normals(poses, obj.tri)
    source = pairs[:, 0]
    glb.mesh(name, poses[source], normals[source], obj.uv[pairs[:, 1]], weights[source],
             {mat: inverse.reshape(-1, 3)})


def squat(glb, names, centers, parents):
    times = np.linspace(0, 2.4, 33)
    tracks = defaultdict(list)
    pelvis = names.index("pelvis")
    pelvis_local = centers[pelvis] - centers[parents[pelvis]]
    for time in times:
        depth = .5 - .5 * math.cos(2 * math.pi * time / times[-1])
        shift = np.array([0, -.280 * depth, -.114 * depth])
        tracks[pelvis, "translation"].append(pelvis_local + shift)
        angles = {"spine_01": .16 * depth, "spine_02": .10 * depth, "spine_03": .095 * depth,
                  "neck_01": -.17 * depth, "head": -.13 * depth}
        for side in ("l", "r"):
            hip, knee, ankle = [centers[names.index(n + "_" + side), 1:] for n in ("thigh", "calf", "foot")]
            upper, lower = knee - hip, ankle - knee
            axis = ankle - (hip + shift[1:])
            distance = np.linalg.norm(axis)
            along = (upper @ upper - lower @ lower + distance ** 2) / (2 * distance)
            bend = math.sqrt(max(0, upper @ upper - along ** 2))
            posed_upper = (along * axis + bend * np.array([axis[1], -axis[0]])) / distance
            posed_lower = axis - posed_upper

            def change(before, after):
                return math.atan2(before[0] * after[1] - before[1] * after[0], before @ after)

            thigh = change(upper, posed_upper)
            shin = change(lower, posed_lower)
            angles.update({f"thigh_{side}": thigh, f"calf_{side}": shin - thigh, f"foot_{side}": -shin,
                           f"upperarm_{side}": -1.32 * depth, f"lowerarm_{side}": -.28 * depth})
        for name, angle in angles.items():
            tracks[names.index(name), "rotation"].append([math.sin(angle / 2), 0, 0, math.cos(angle / 2)])
    glb.animation(times, tracks)


def build(cache, destination, gender):
    obj = Obj(cache / "base.obj")
    raw = partial(target, cache, count=len(obj.points))
    points = obj.points * .1 + sum(raw(f"{base}-{gender}-young") for base in ETHNIC_BASES) / len(ETHNIC_BASES)
    body_ids = np.array(sorted(obj.members["body"]))
    floor = np.array([0, points[body_ids, 1].min(), 0])
    reference_height = np.ptp(points[body_ids, 1])
    units = 1.73 / reference_height
    points = (points - floor) * units
    # Comfortable stance leaves room for both thighs at the upper end of the weight range.
    points[:, 0] += .046 * np.tanh(points[:, 0] / .074) * (1 - sstep(.65, 1.015, points[:, 1]))
    reference = (points / units + floor) * 10
    names, parents, centers, weights = build_rig(cache, obj, points)
    body_tri = obj.tri[obj.groups == "body"]
    settle_lips(points, body_tri)
    normals = smooth_normals(points, body_tri)
    keys, arms, along = anatomical_keys(points, body_tri, weights, names, centers, normals,
                                        lambda name: units * raw(name), gender)
    pack = cache / "pack"
    glb = Glb()
    skin_file = pack / f"skins/young_caucasian_{gender}/young_lightskinned_{gender}_diffuse.png"
    skin = glb.material("Skin", (1, 1, 1), .66, texture(skin_file, 2048))
    glb.doc["materials"][skin]["normalTexture"] = {"index": glb.texture("Skin detail", skin_detail(skin_file)), "scale": .25}
    jersey = glb.material("Jersey", (.19, .23, .26), .87, knit_texture())
    shorts = glb.material("Shorts", (.05, .067, .08), .9)
    bra = glb.material("SportsBra", (.19, .23, .26), .87) if gender == "female" else None
    knit = glb.doc["materials"][jersey]["pbrMetallicRoughness"]["baseColorTexture"]
    for material in [shorts] + ([bra] if bra is not None else []):
        glb.doc["materials"][material]["pbrMetallicRoughness"]["baseColorTexture"] = knit
    shoes = glb.material("Trainers", (.88, .88, .88), .83,
                         texture(pack / "clothes/shoes05/shoes05_diffuse.png", 512, grey=True))
    hair = glb.material("Hair", (.65, .56, .49), .82, texture(pack / "hair/short01/short01_diffuse.png", 512, alpha=True), True)
    brow = glb.material("Brows", (.58, .50, .46), .86, texture(pack / "eyebrows/eyebrow001/eyebrow001.png", 256, alpha=True), True)
    eyes = glb.material("Eyes", (.94, .94, .94), .36, texture(pack / "eyes/materials/grey_eye.png", 256))
    accessories = []
    hide = set()
    tree = cKDTree(points[body_ids])
    for label, base, mat in (
        ("Trainers", pack / "clothes/shoes05/shoes05", shoes),
        ("Hair", pack / "hair/short01/short01", hair),
        ("Brows", pack / "eyebrows/eyebrow001/eyebrow001", brow),
        ("Eyes", cache / "eyes", eyes),
    ):
        mesh = Obj(base.with_suffix(".obj"))
        fitted, removed = fitted_proxy(base.with_suffix(".mhclo"), reference, floor)
        fitted *= units
        assert fitted.shape == mesh.points.shape, label
        if label == "Trainers":
            hide.update(removed)
            dist, idx = tree.query(fitted, k=4)
            proximity = (dist + .001) ** -2
            proximity /= proximity.sum(axis=1, keepdims=True)
            attachment = np.einsum("ni,nij->nj", proximity, weights[body_ids[idx]])
        else:
            attachment = np.zeros((len(fitted), len(names)))
            attachment[:, names.index("head")] = 1
        accessories.append((label, mesh, fitted, attachment, mat))

    shirt_field, shorts_field, bra_field = clothing_fields(points, arms, along, centers, names)
    relax_forearms(points, keys, names, centers, weights)
    glb.rig(names, parents, centers)
    keep = (obj.groups == "body") & ~np.all(np.isin(obj.tri, list(hide)), axis=1)
    garment_fields = [(shorts_field, shorts)]
    if bra is not None:
        garment_fields.append((bra_field, bra))
    garment_fields.append((shirt_field, jersey))
    vi, ti, mix, groups = split_surface(obj.tri[keep], obj.tex_tri[keep], garment_fields, skin)

    def interpolate(values, ids=vi):
        return np.einsum("ni,nij->nj", mix, values[ids])

    base_normals = normalized(interpolate(smooth_normals(points, body_tri)))
    morphs = {}
    for name, delta in keys.items():
        displacement = interpolate(delta)
        changed_normals = normalized(interpolate(smooth_normals(points + delta, body_tri)))
        normal_delta = changed_normals - base_normals
        displacement[np.abs(displacement) < 1e-7] = 0
        normal_delta[np.abs(normal_delta) < 1e-6] = 0
        morphs[name] = (displacement, normal_delta)
    surface_points = interpolate(points)
    skinning = fit_joint_weights(surface_points, interpolate(weights), names, centers)
    morphs = refine_surface(surface_points, np.concatenate(list(groups.values())), morphs)
    glb.mesh("Athlete", surface_points, base_normals, interpolate(obj.uv, ti), skinning, groups, morphs)
    # Variants swap materials on one skinned surface, including in external glTF viewers.
    glb.doc["extensionsUsed"] = ["KHR_materials_variants"]
    glb.doc["extensions"] = {"KHR_materials_variants": {"variants": [{"name": "Assessment"}]}}
    for prim in glb.doc["meshes"][0]["primitives"]:
        if prim["material"] == jersey:
            prim["extensions"] = {"KHR_materials_variants": {"mappings": [{"material": skin, "variants": [0]}]}}
    for label, mesh, fitted, attachment, mat in accessories:
        surface_mesh(glb, mesh, fitted, attachment, mat, label)
    squat(glb, names, centers, parents)
    glb.doc["asset"]["copyright"] = "Adapted from MakeHuman Community CC0 system assets"
    glb.doc["asset"]["extras"] = {"gender": gender, "heightMeters": float(points[body_ids, 1].max()),
                                 "bodyParamsVersion": 2}
    glb.save(destination, gender)
    print(f"{len(names)} joints, {len(morphs)} regional shape keys, {sum(map(len, groups.values()))} body triangles")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, required=True, help="Local directory for upstream CC0 sources")
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parents[1] / "assets" / "avatar")
    args = parser.parse_args()
    fetch_sources(args.cache)
    for gender in GENDERS:
        build(args.cache, args.output, gender)
