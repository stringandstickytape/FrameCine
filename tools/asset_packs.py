#!/usr/bin/env python3
"""The asset packs of a release (docs/packaging.md, "Asset packs").

The large folders that change seldom are not in the package. Each is a pack: one .tar.gz in a GitHub release of its
own, named by the pack's id. The package holds ASSETS.json, which says where each pack is, and the player fetches a
pack only when its id is not the one it has (app/scripts/update/assets.gd). So an update that changes no pack
downloads none.

A pack's id is made from the committed files (the paths and blob ids of `git ls-tree`), so the same files give the
same id on any PC, and a published pack is used again as it is.

  asset_packs.py ids                      one line for each pack: name id tag file
  asset_packs.py pack STAGE --cache DIR   for a package staged in STAGE (its app/ as committed): makes each pack's
                 [--keep]                 archive in DIR if it is not there, takes the pack's files out of STAGE and
                                          writes STAGE/ASSETS.json. --keep leaves the files in and writes each
                                          pack's marker, for a package that needs no download.
"""
import gzip
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RELEASES = "https://github.com/stringandstickytape/FrameCine/releases/download"

# name, the folders (from the package's top folder), and what the pack is, for the release's text.
PACKS = [
    ("flora", ["app/environments/flora"], "the plants, trees and far scenery of the journeys"),
    ("routes", ["app/environments/routes"], "the roads and railway lines of the journeys"),
]


def pack_id(paths):
    out = subprocess.run(["git", "-C", REPO, "ls-tree", "-r", "HEAD", "--"] + paths, check=True,
                         capture_output=True).stdout
    if not out.strip():
        raise SystemExit("no committed files under %s" % paths)
    return hashlib.sha256(out).hexdigest()[:16]


def plan():
    out = []
    for name, paths, what in PACKS:
        i = pack_id(paths)
        tag = "assets-%s-%s" % (name, i)
        out.append({"name": name, "id": i, "tag": tag, "file": "framecine-%s.tar.gz" % tag, "paths": paths,
                    "what": what})
    return out


def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def build(stage, pack, dest):
    """The pack's files as STAGE holds them: sorted, no owner, no times, modes 644 and 755."""
    def fix(ti):
        ti.uid = ti.gid = 0
        ti.uname = ti.gname = ""
        ti.mtime = 0
        ti.mode = 0o755 if ti.isdir() else 0o644
        return ti
    part = dest + ".part"
    with open(part, "wb") as raw:
        with gzip.GzipFile(filename="", mode="wb", fileobj=raw, compresslevel=6, mtime=0) as gz:
            with tarfile.open(fileobj=gz, mode="w", format=tarfile.GNU_FORMAT) as t:
                for p in pack["paths"]:
                    full = os.path.join(stage, *p.split("/"))
                    if not os.path.isdir(full):
                        raise SystemExit("%s: no folder %s in the staged package" % (pack["name"], p))
                    t.add(full, arcname=p, filter=fix)
    os.replace(part, dest)


def count(stage, pack):
    files = size = 0
    for p in pack["paths"]:
        for folder, _dirs, names in os.walk(os.path.join(stage, *p.split("/"))):
            for n in names:
                files += 1
                size += os.path.getsize(os.path.join(folder, n))
    return files, size


def main(argv):
    if len(argv) >= 2 and argv[1] == "ids":
        for p in plan():
            print(p["name"], p["id"], p["tag"], p["file"])
        return 0
    if len(argv) >= 5 and argv[1] == "pack" and argv[3] == "--cache":
        stage, cache, keep = argv[2], argv[4], "--keep" in argv[5:]
        os.makedirs(cache, exist_ok=True)
        packs = []
        for p in plan():
            dest = os.path.join(cache, p["file"])
            files, size = count(stage, p)
            if not os.path.isfile(dest):
                build(stage, p, dest)
                print("asset pack %s: built %s" % (p["name"], dest))
            else:
                print("asset pack %s: %s is there already" % (p["name"], dest))
            packs.append({"name": p["name"], "id": p["id"], "url": "%s/%s/%s" % (RELEASES, p["tag"], p["file"]),
                          "size": os.path.getsize(dest), "sha256": sha256_of(dest), "paths": p["paths"],
                          "files": files, "bytes": size})
            if keep:
                with open(os.path.join(stage, "assets-%s.id" % p["name"]), "wb") as f:
                    f.write((p["id"] + "\n").encode())
            else:
                for path in p["paths"]:
                    shutil.rmtree(os.path.join(stage, *path.split("/")))
        with open(os.path.join(stage, "ASSETS.json"), "wb") as f:
            f.write((json.dumps({"packs": packs}, indent=2) + "\n").encode("utf-8"))
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
