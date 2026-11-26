#!/usr/bin/env python3
"""Takes loose parts out of a .glb without Blender: every triangle of a connected part whose bounding box lies inside
a given box is made empty (its three indices set to the first), so no buffer moves and nothing else changes.

  python tools/glb_drop_parts.py FILE.glb MESH_NAME x0,y0,z0,x1,y1,z1 [MESH_NAME box ...] [--dry-run]

Used on 2026-11-26 for the M1 Grand Tour's front seat belts (app/environments/m1_grand_tour/gt_2004_interior.glb):
  GT_mat_hard_trim -0.83,0.27,-0.75,-0.59,0.99,-0.64   GT_mat_hard_trim 0.59,0.27,-0.75,0.83,0.99,-0.64
  GT_mat_soft_trim -0.89,0.13,-0.73,-0.83,0.95,-0.63   GT_mat_soft_trim 0.83,0.13,-0.73,0.89,0.95,-0.63
"""
import collections
import json
import struct
import sys


def main() -> int:
    args = [a for a in sys.argv[1:] if a != "--dry-run"]
    dry = "--dry-run" in sys.argv
    if len(args) < 3 or len(args) % 2 == 0:
        print(__doc__)
        return 2
    path = args[0]
    data = bytearray(open(path, "rb").read())
    json_len = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(bytes(data[20:20 + json_len]))
    bin0 = 20 + json_len + 8

    def view(accessor_index):
        acc = doc["accessors"][accessor_index]
        bv = doc["bufferViews"][acc["bufferView"]]
        return acc, bv, bin0 + bv.get("byteOffset", 0) + acc.get("byteOffset", 0)

    dropped = 0
    for mesh_name, box_text in zip(args[1::2], args[2::2]):
        box = [float(v) for v in box_text.split(",")]
        mesh = next(m for m in doc["meshes"] if m["name"] == mesh_name)
        for prim in mesh["primitives"]:
            acc, bv, off = view(prim["attributes"]["POSITION"])
            stride = bv.get("byteStride", 12)
            pos = [struct.unpack_from("<3f", data, off + k * stride) for k in range(acc["count"])]
            iacc, _, ioff = view(prim["indices"])
            fmt = {5123: "<H", 5125: "<I"}[iacc["componentType"]]
            size = struct.calcsize(fmt)
            idx = [struct.unpack_from(fmt, data, ioff + k * size)[0] for k in range(iacc["count"])]
            # Parts: triangles joined through vertices at the same place.
            place = {}
            rep = [place.setdefault(tuple(round(c, 4) for c in v), len(place)) for v in pos]
            parent = list(range(len(place)))

            def find(x):
                while parent[x] != x:
                    parent[x] = parent[parent[x]]
                    x = parent[x]
                return x

            for t in range(0, len(idx), 3):
                a, b, c = (rep[idx[t + d]] for d in range(3))
                parent[find(a)] = find(b)
                parent[find(c)] = find(b)
            parts = collections.defaultdict(list)
            for t in range(0, len(idx), 3):
                parts[find(rep[idx[t]])].append(t)
            for tris in parts.values():
                verts = [pos[idx[t + d]] for t in tris for d in range(3)]
                lo = [min(v[i] for v in verts) for i in range(3)]
                hi = [max(v[i] for v in verts) for i in range(3)]
                if all(lo[i] >= box[i] and hi[i] <= box[i + 3] for i in range(3)) and idx[tris[0]] != idx[tris[0] + 1]:
                    print("%s: a part of %d triangles, %s to %s" % (mesh_name, len(tris), [round(v, 2) for v in lo],
                                                                   [round(v, 2) for v in hi]))
                    dropped += len(tris)
                    for t in tris:
                        for d in range(3):
                            struct.pack_into(fmt, data, ioff + (t + d) * size, idx[0])
    print("%d triangles emptied%s" % (dropped, " (dry run: nothing written)" if dry else ""))
    if not dry and dropped:
        open(path, "wb").write(data)
    return 0


if __name__ == "__main__":
    sys.exit(main())
