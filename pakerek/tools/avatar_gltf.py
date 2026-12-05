"""Write Pakerek's uncompressed glTF 2.0 asset and its local-file browser copy."""

import base64
import gzip
import json
import struct
from pathlib import Path

import numpy as np


class Glb:
    def __init__(self):
        self.data = bytearray()
        self.doc = {
            "asset": {"version": "2.0", "generator": "Pakerek • HM08 character builder"},
            "scene": 0, "scenes": [{"name": "Pakerek", "nodes": []}],
            "nodes": [], "skins": [], "meshes": [], "animations": [], "materials": [],
            "textures": [], "images": [], "samplers": [{"magFilter": 9729, "minFilter": 9987}],
            "accessors": [], "bufferViews": [],
        }

    def view(self, data, target=None):
        self.data.extend(bytes(-len(self.data) % 4))
        view = {"buffer": 0, "byteOffset": len(self.data), "byteLength": len(data)}
        if target:
            view["target"] = target
        self.data.extend(data)
        self.doc["bufferViews"].append(view)
        return len(self.doc["bufferViews"]) - 1

    def accessor(self, data, kind, *, target=None, bounds=False, sparse=False):
        values = np.ascontiguousarray(data)
        types = {"uint8": 5121, "uint16": 5123, "uint32": 5125, "float32": 5126}
        accessor = {"type": kind, "componentType": types[values.dtype.name], "count": len(values)}
        if bounds:
            accessor["min"] = np.atleast_1d(values.min(0)).tolist()
            accessor["max"] = np.atleast_1d(values.max(0)).tolist()
        if sparse:
            changed = np.flatnonzero(np.any(values != 0, axis=1))
            if changed.size:
                indices = changed.astype("<u2" if len(values) < 65536 else "<u4")
                accessor["sparse"] = {
                    "count": len(changed),
                    "indices": {"bufferView": self.view(indices.tobytes()), "componentType": types[indices.dtype.name]},
                    "values": {"bufferView": self.view(values[changed].tobytes())},
                }
        else:
            accessor["bufferView"] = self.view(values.tobytes(), target)
        self.doc["accessors"].append(accessor)
        return len(self.doc["accessors"]) - 1

    def texture(self, name, image):
        payload, mime = image
        index = len(self.doc["textures"])
        self.doc["images"].append({"name": name, "bufferView": self.view(payload), "mimeType": mime})
        self.doc["textures"].append({"sampler": 0, "source": index})
        return index

    def material(self, name, rgb, roughness, image=None, alpha=False):
        pbr = {"baseColorFactor": [*rgb, 1], "roughnessFactor": roughness, "metallicFactor": 0}
        material = {"name": name, "pbrMetallicRoughness": pbr}
        if image:
            pbr["baseColorTexture"] = {"index": self.texture(name, image)}
        if alpha:
            material.update(alphaMode="MASK", alphaCutoff=.40, doubleSided=True)
        self.doc["materials"].append(material)
        return len(self.doc["materials"]) - 1

    def rig(self, names, parents, centers):
        for i, name in enumerate(names):
            parent = parents[i]
            local = centers[i] if parent < 0 else centers[i] - centers[parent]
            node = {"name": name, "translation": local.tolist()}
            children = np.flatnonzero(parents == i).tolist()
            if children:
                node["children"] = children
            self.doc["nodes"].append(node)
        root = int(np.flatnonzero(parents < 0)[0])
        self.doc["scenes"][0]["nodes"].append(root)
        matrices = np.tile(np.eye(4, dtype="<f4"), (len(names), 1, 1))
        matrices[:, 3, :3] = -centers
        self.doc["skins"].append({"name": "Pakerek athletic rig", "skeleton": root,
                                  "joints": list(range(len(names))),
                                  "inverseBindMatrices": self.accessor(matrices.reshape(-1, 16), "MAT4")})

    def mesh(self, name, points, normals, uv, weights, groups, morphs=None):
        joint_ids = np.argsort(-weights, axis=1, kind="stable")[:, :4]
        top = np.take_along_axis(weights, joint_ids, axis=1)
        top /= top.sum(axis=1, keepdims=True)
        joint_ids[top < 1e-8] = 0
        assert np.isfinite(top).all()
        mesh = {"name": name, "primitives": []}
        if morphs:
            mesh["extras"] = {"targetNames": list(morphs)}
            mesh["weights"] = [0.0] * len(morphs)
        for material, triangles in groups.items():
            vertices, idx = np.unique(np.asarray(triangles).reshape(-1), return_inverse=True)
            idx = idx.astype("<u2" if len(vertices) < 65536 else "<u4")
            attributes = {
                "POSITION": self.accessor(points[vertices].astype("<f4"), "VEC3", target=34962, bounds=True),
                "NORMAL": self.accessor(normals[vertices].astype("<f4"), "VEC3", target=34962),
                "TEXCOORD_0": self.accessor(uv[vertices].astype("<f4"), "VEC2", target=34962),
                "JOINTS_0": self.accessor(joint_ids[vertices].astype("u1"), "VEC4", target=34962),
                "WEIGHTS_0": self.accessor(top[vertices].astype("<f4"), "VEC4", target=34962),
            }
            prim = {"attributes": attributes, "material": material,
                    "indices": self.accessor(idx, "SCALAR", target=34963)}
            if morphs:
                prim["targets"] = [{
                    "POSITION": self.accessor(delta[vertices].astype("<f4"), "VEC3", sparse=True, bounds=True),
                    "NORMAL": self.accessor(normal_delta[vertices].astype("<f4"), "VEC3", sparse=True),
                } for delta, normal_delta in morphs.values()]
            mesh["primitives"].append(prim)
        node = {"name": name, "mesh": len(self.doc["meshes"]), "skin": 0}
        self.doc["meshes"].append(mesh)
        self.doc["scenes"][0]["nodes"].append(len(self.doc["nodes"]))
        self.doc["nodes"].append(node)

    def animation(self, times, tracks):
        time = self.accessor(times.astype("<f4"), "SCALAR", bounds=True)
        clip = {"name": "Squat", "channels": [], "samplers": []}
        for (joint, path), values in tracks.items():
            kind = "VEC4" if path == "rotation" else "VEC3"
            sample = {"input": time, "output": self.accessor(np.asarray(values, dtype="<f4"), kind)}
            clip["channels"].append({"sampler": len(clip["samplers"]), "target": {"node": joint, "path": path}})
            clip["samplers"].append(sample)
        self.doc["animations"].append(clip)

    def save(self, directory, gender):
        directory = Path(directory)
        directory.mkdir(parents=True, exist_ok=True)
        self.data.extend(bytes(-len(self.data) % 4))
        self.doc["buffers"] = [{"byteLength": len(self.data)}]
        encoded = json.dumps(self.doc, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode()
        encoded += b" " * (-len(encoded) % 4)
        total = 28 + len(encoded) + len(self.data)
        blob = (struct.pack("<4sIIII", b"glTF", 2, total, len(encoded), 0x4E4F534A) + encoded
                + struct.pack("<II", len(self.data), 0x004E4942) + self.data)
        suffix = "-female" if gender == "female" else ""
        (directory / f"pakerek-athlete{suffix}.glb").write_bytes(blob)
        offline = base64.b64encode(gzip.compress(blob, compresslevel=8, mtime=0)).decode("ascii")
        (directory / f"athlete{suffix}-offline.js").write_text(
            f'globalThis.PakerekAthleteData ??= {{}};\nglobalThis.PakerekAthleteData.{gender}="{offline}";\n', encoding="ascii")
