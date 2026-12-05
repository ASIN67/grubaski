"""Check the actual exported GLB in motion. Requires NumPy, SciPy and PyMeshLab."""

import argparse
import json
import struct
from pathlib import Path

import numpy as np


class Asset:
    def __init__(self, path):
        blob = path.read_bytes()
        magic, version, length, json_length = struct.unpack_from("<4sIII", blob)
        assert (magic, version, length) == (b"glTF", 2, len(blob))
        self.doc = json.loads(blob[20:20 + json_length])
        self.buffer = blob[28 + json_length:]

    def read(self, index):
        accessor = self.doc["accessors"][index]
        dtypes = {5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[accessor["type"]]
        dtype = dtypes[accessor["componentType"]]

        def block(view, shape, kind):
            start = self.doc["bufferViews"][view].get("byteOffset", 0)
            return np.frombuffer(self.buffer, kind, count=int(np.prod(shape)), offset=start).reshape(shape)

        shape = (accessor["count"], width)
        values = (block(accessor["bufferView"], shape, dtype).copy()
                  if "bufferView" in accessor else np.zeros(shape, dtype=dtype))
        if "sparse" in accessor:
            sparse = accessor["sparse"]
            n = sparse["count"]
            ids = block(sparse["indices"]["bufferView"], (n,), dtypes[sparse["indices"]["componentType"]])
            values[ids] = block(sparse["values"]["bufferView"], (n, width), dtype)
        return values


def load_body(asset):
    mesh = next(mesh for mesh in asset.doc["meshes"] if mesh["name"] == "Athlete")
    positions, joints, weights, morphs, faces = [], [], [], [], []
    offset = 0
    for prim in mesh["primitives"]:
        attrs = prim["attributes"]
        base = asset.read(attrs["POSITION"])
        positions.append(base)
        joints.append(asset.read(attrs["JOINTS_0"]))
        weights.append(asset.read(attrs["WEIGHTS_0"]))
        morphs.append([asset.read(t["POSITION"]) for t in prim["targets"]])
        faces.append(asset.read(prim["indices"]).reshape(-1, 3).astype(np.int32) + offset)
        offset += len(base)
    points = np.vstack(positions)
    targets = np.concatenate(morphs, axis=1)
    names = mesh["extras"]["targetNames"]
    assert len(set(names)) == len(targets) == 21
    assert np.linalg.matrix_rank(targets.reshape(len(names), -1).astype(float)) == len(names)
    assert np.all(np.max(np.linalg.norm(targets, axis=2), axis=1) > .005)
    assert np.allclose(np.vstack(weights).sum(axis=1), 1)
    return points, np.vstack(faces), np.vstack(joints), np.vstack(weights), targets, names


def skin_poses(asset, samples):
    from scipy.spatial.transform import Rotation, Slerp
    skin = asset.doc["skins"][0]
    nodes = asset.doc["nodes"]
    joint_nodes = skin["joints"]
    names = [nodes[n]["name"] for n in joint_nodes]
    inverse = asset.read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    centers = -inverse[:, :3, 3]
    parents = np.full(len(names), -1)
    for i, n in enumerate(joint_nodes):
        for child in nodes[n].get("children", []):
            parents[joint_nodes.index(child)] = i
    clip = next(clip for clip in asset.doc["animations"] if clip["name"] == "Squat")
    positions = np.tile([nodes[n]["translation"] for n in joint_nodes], (samples, 1, 1))
    rotations = np.tile(np.eye(3), (samples, len(names), 1, 1))
    for channel in clip["channels"]:
        target = channel["target"]
        i = joint_nodes.index(target["node"])
        sampler = clip["samplers"][channel["sampler"]]
        time = asset.read(sampler["input"]).ravel()
        values = asset.read(sampler["output"])
        # The return is symmetric. Sample each key and the interpolated midpoint on descent.
        assert np.allclose(values, values[::-1], atol=1e-6)
        sample_times = np.linspace(time[0], float(time[-1]) / 2, samples)
        if target["path"] == "rotation":
            rotations[:, i] = Slerp(time, Rotation.from_quat(values))(sample_times).as_matrix()
        else:
            positions[:, i] = np.column_stack([np.interp(sample_times, time, v) for v in values.T])
    matrices = np.tile(np.eye(4), (samples, len(names), 1, 1))
    matrices[:, :, :3, :3] = rotations
    matrices[:, :, :3, 3] = positions
    for i, parent in enumerate(parents):
        if parent >= 0:
            assert parent < i
            matrices[:, i] = matrices[:, parent] @ matrices[:, i]
    for name in ("foot_l", "foot_r"):
        i = names.index(name)
        assert np.max(np.linalg.norm(matrices[:, i, :3, 3] - centers[i], axis=1)) < .001
    return matrices @ inverse, dict(zip(names, centers))


def double_area(points, faces):
    tri = points[faces]
    return np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)


def cases(names):
    muscles = np.array([n.startswith("Muscle_") for n in names], float)
    fat = np.array([n.startswith("Fat_") and n != "Fat_Overall" for n in names], float)
    single = dict(zip(names, np.eye(len(names))))
    thin, heavy, light, strong = (single[n] for n in
                                  ("Weight_Thin", "Fat_Overall", "Build_Light", "Build_Athletic"))
    # Match avatar-params.js, including attenuation at maximum adiposity.
    return {"Neutral": np.zeros(len(names)), "Fat": heavy + .62 * fat,
            "All": heavy + .62 * fat + .54 * muscles + .75 * strong,
            "Muscles": muscles + strong, "Thin": thin + light,
            "LeanStrong": thin + strong + muscles, "HeavyLight": heavy + light + .62 * fat,
            "AllNeutral": strong + muscles + fat, "AllThin": thin + strong + muscles + fat,
            "RawAll": np.ones(len(names)), **single}


def smoothness(points, faces):
    """Compare dihedral angles and dimensionless Laplacian curvature on welded edges."""
    edges = np.sort(faces[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2), axis=1)
    order = np.lexsort(edges.T)
    same = np.all(edges[order[:-1]] == edges[order[1:]], axis=1)
    left, right = order[:-1][same] // 3, order[1:][same] // 3
    a, b = faces[:, [0, 1, 2]].ravel(), faces[:, [1, 2, 0]].ravel()
    def measure(p):
        tri = p[faces]
        n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
        norm = np.linalg.norm(n, axis=1)
        assert norm.min() > 1e-14, "degenerate triangle"
        n /= norm[:, None]
        angle = np.degrees(np.arccos(np.clip((n[left] * n[right]).sum(1), -1, 1)))
        edge = p[b] - p[a]
        edge /= np.linalg.norm(edge, axis=1)[:, None]
        lap = np.stack([np.bincount(a, v) for v in edge.T], axis=1) / np.bincount(a)[:, None]
        return angle, np.linalg.norm(lap, axis=1)
    angle, curvature = measure(points.astype(float))
    def check(base, label):
        changed, curve = measure(base.astype(float))
        jump = (changed - angle).max()
        bend = (curve - curvature).max()
        assert jump < 30 and bend < .22, (label, "crease", jump, bend)
    return check


def verify(path):
    import pymeshlab
    asset = Asset(path)
    for mesh in asset.doc["meshes"]:
        for prim in mesh["primitives"]:
            uv = asset.read(prim["attributes"]["TEXCOORD_0"])
            corners = uv[asset.read(prim["indices"]).reshape(-1, 3)]
            a, b = corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]
            assert np.all(abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) > 1e-14), mesh["name"]
    points, faces, joints, weights, targets, names = load_body(asset)
    poses, centers = skin_poses(asset, 33)
    _, unique, remap = np.unique(points.astype(float).round(7), axis=0, return_index=True, return_inverse=True)
    welded = remap[faces].astype(np.int32)
    face_centers = points[faces].mean(axis=1)
    articulation = np.zeros(len(faces), dtype=bool)
    for prefix in ("upperarm", "thigh", "calf"):
        for side in ("l", "r"):
            articulation |= np.linalg.norm(face_centers - centers[prefix + "_" + side], axis=1) < .14
    combinations = cases(names)
    smooth = smoothness(points[unique], welded)
    for label, amount in combinations.items():
        base = points + np.einsum("i,ijk->jk", amount, targets)
        smooth(base[unique], label)
        initial = double_area(base, faces)
        check = articulation & (initial > 2e-8)
        for i, pose in enumerate(poses):
            vertices = np.zeros(base.shape)
            for j in range(4):
                bone = pose[joints[:, j]]
                vertices += weights[:, j, None] * (np.einsum("nij,nj->ni", bone[:, :3, :3], base) + bone[:, :3, 3])
            assert np.max(np.linalg.norm(vertices - vertices[unique][remap], axis=1)) < 2e-6, (label, i, "open seam")
            ratio = double_area(vertices, faces[check]) / initial[check]
            assert np.min(ratio) > .10, (label, i, "collapsed joint face", np.min(ratio))
            scan = pymeshlab.MeshSet()
            scan.add_mesh(pymeshlab.Mesh(vertices[unique], welded))
            scan.compute_selection_by_self_intersections_per_face()
            assert not scan.current_mesh().face_selection_array().any(), (label, i, "body self-intersection")
        print(f"{label}: {len(poses)} poses passed", flush=True)
    print(f"{len(combinations) * len(poses)} posed body meshes checked.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("asset", nargs="*", type=Path)
    directory = Path(__file__).resolve().parents[1] / "assets" / "avatar"
    for path in parser.parse_args().asset or [directory / f"pakerek-athlete{s}.glb" for s in ("", "-female")]:
        print(path.name, flush=True)
        verify(path)
