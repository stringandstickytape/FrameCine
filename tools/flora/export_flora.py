#!/usr/bin/env python3
"""Exports a chosen set of plants from the owner's plant library (their own game's Assets/Plants) into the app's
flora folder (app/environments/flora; docs/environments/flora.md), in the form scripts/env/flora/flora_library.gd
loads at run time with no editor import step.

  python tools/flora/export_flora.py --library GAME_ROOT [--set tools/flora/m1_set.json] [--out app/environments/flora]
                                     [--packer ~/src/flora_pack/flora_pack] [--only id,id] [--effort 98]

GAME_ROOT is the game project's folder (it holds Assets/Plants, the plant library's authoring records under _archive and
its texture ledger under docs). It is only read. Can also be given as the environment variable FLORA_LIBRARY.

For each entry of the set (an app id, the library species and variant, a kind and a wind class):
  1. checks where every texture the plant uses came from (the library's own records: generator sidecars, prompts,
     source records) and leaves the plant out when a record names a licence other than the owner's own or public
     domain (some library trees use bark or leaves from an asset store; they are not ours to publish);
  2. reads its four mesh LODs (plant-meshbin-v2), merges surfaces that share a texture and a cut-out mode (leaf and
     dead-leaf cards become one surface, a per-vertex flag telling them apart), and writes each LOD as a .fmesh;
  3. writes each texture as a .mtex (ASTC 4 x 4 for cut-outs, whose alpha needs the precision; ASTC 8 x 8 for opaque
     bark), its mip levels made here: colour bled into the transparent texels so edges do not darken, alpha remapped so
     the library's own cut-off sits at 0.5, and each level's alpha scaled so the cut-out keeps its coverage;
  4. cuts the plant's impostor tile out of the library's BC7 atlas pages (decoded here: the headset's GPU has no BC7),
     and writes its colour (ASTC 4 x 4, alpha kept) and its view-space normal with canopy occlusion (ASTC 8 x 8);
  5. writes flora.json: per plant its id, kind, size, LODs (file, triangles, the distance each is for), impostor,
     materials, wind class, season data and origin.

Output is deterministic for the same library and set (sorted keys, no dates, fixed encoder settings).

.fmesh (little endian): "FMSH", version 1, surface count, raw payload size, packed size, AABB min xyz and max xyz
(f32), then the payload packed with zlib (Godot's COMPRESSION_DEFLATE). Payload, per surface: slot index, vertex count,
index count (u32 each); positions (3 f32 a vertex), normals (3 f32), UVs (2 f32), custom (4 u8: wind weight, canopy
occlusion, card random, dead leaf), indices (u32).

Needs Python 3 with Pillow (11 or later decodes BC7), NumPy and SciPy. The packer (tools/flora/make-packer.sh) runs
in WSL on Windows (wsl -e), directly elsewhere.
"""
import argparse
import hashlib
import json
import math
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib

import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
DEFAULT_OUT = os.path.join(REPO, "app", "environments", "flora")
# Pixels a radian on the headset (about 20 a degree): the LOD distances are where a level's detail meets the screen's.
PIXELS_PER_RADIAN = 1146.0
# A mesh LOD's far end as a share of the impostor distance.
LOD_SHARE = [0.22, 0.4, 0.65, 1.0]
# The impostor tier each kind takes (the library's own names).
TREE_TIER = "main_tree_high_256"
# Season ramps (the library's phenology catalogue, PlantPhenology).
RAMPS = {
    "birch_autumn": [(0.0, "#B8A83C"), (0.55, "#E3C63F"), (1.0, "#C79A55")],
    "oak_autumn": [(0.0, "#9C8B3A"), (0.6, "#C08A3E"), (1.0, "#8F5D33")],
    "copper_brown": [(0.0, "#987A43"), (0.62, "#B86B36"), (1.0, "#74472F")],
    "amber": [(0.0, "#A49A3D"), (0.55, "#DFA52F"), (1.0, "#966332")],
    "crimson": [(0.0, "#95823F"), (0.58, "#B83B43"), (1.0, "#68334F")],
    "pale_fade": [(0.0, "#91A45D"), (0.52, "#AAA65E"), (1.0, "#A58F6C")],
    "birch_spring": [(0.0, "#A9D468")],
    "oak_spring": [(0.0, "#97AE4F")],
}
# Licence words that keep a file out (a record naming any other licence than the owner's own or public domain).
ALLOWED_LICENCE = re.compile(r"public domain|cc0", re.I)


def fail(msg):
    print("export_flora: " + msg, file=sys.stderr)
    sys.exit(1)


def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def wsl_path(p):
    p = os.path.abspath(p)
    return "/mnt/" + p[0].lower() + p[2:].replace("\\", "/")


# --- provenance -------------------------------------------------------------------------------------------------------

class Library:
    def __init__(self, root):
        self.root = root
        self.plants = os.path.join(root, "Assets", "Plants")
        self.lib = os.path.join(self.plants, "Library")
        self.demo = os.path.join(root, "_archive", "prototypes", "whole-plants", "plant-library-threejs", "project-demo")
        for p in (self.lib, self.demo):
            if not os.path.isdir(p):
                fail("not the game's folder (no %s)" % os.path.relpath(p, root))
        self.pipeline = {}
        tdir = os.path.join(self.plants, "TreePipeline", "trees")
        for name in sorted(os.listdir(tdir)):
            if name.endswith(".tree.pipeline.json"):
                r = load_json(os.path.join(tdir, name))
                vid = r.get("packageSettings", {}).get("variant", {}).get("variantId")
                if vid:
                    self.pipeline[vid] = r
        ledger = os.path.join(root, "docs", "canonical", "plant-texture-native-alpha-regeneration-ledger.json")
        self.ledger = {}
        if os.path.isfile(ledger):
            for t in load_json(ledger).get("textures", []):
                self.ledger[t.get("projectTexture", "")] = t.get("regeneration", {}).get("state", "")
        self._atlas_tiles = None

    def species(self, sid):
        return load_json(os.path.join(self.lib, "species", sid, "species.package.json"))

    def species_config(self, sid):
        p = os.path.join(self.demo, "species", sid + ".json")
        return load_json(p) if os.path.isfile(p) else {}

    def texture_path(self, ref):
        # Species packages name runtime textures as outputs/textures/<class>/<file>.
        rel = ref.split("textures/", 1)[1]
        return os.path.join(self.lib, "textures", rel.replace("/", os.sep))

    def atlas_tiles(self):
        """tileId -> [(manifest, tile)] over every impostor page."""
        if self._atlas_tiles is None:
            self._atlas_tiles = {}
            adir = os.path.join(self.lib, "atlases")
            for name in sorted(os.listdir(adir)):
                if name.endswith(".manifest.json"):
                    m = load_json(os.path.join(adir, name))
                    m["_file"] = name
                    for t in m.get("tiles", []):
                        self._atlas_tiles.setdefault(t["tileId"], []).append((m, t))
        return self._atlas_tiles


def _sidecar_origin(path):
    """What a source picture's sidecars say: (origin text, excluded reason or None)."""
    base, _ = os.path.splitext(path)
    src = base + ".source.json"
    if os.path.isfile(src):
        r = load_json(src)
        lic = str(r.get("licence", r.get("license", "")))
        if lic and not ALLOWED_LICENCE.search(lic):
            return None, "%s: licence '%s'" % (os.path.basename(src), lic.split("(")[0].strip())
        return "public domain picture (%s)" % r.get("provider", "record"), None
    for sidecar in (".openrouter.json", ".openai.json"):
        if os.path.isfile(base + sidecar):
            r = load_json(base + sidecar)
            return "generated by an image model (%s) from a written prompt" % r.get("model", "unknown"), None
    if "openrouter-candidates" in path.replace("\\", "/"):
        return "generated by an image model through OpenRouter from a written prompt", None
    return None, None


def provenance(lib, entry, sp, variant):
    """(origin dict, excluded reason or None) for a plant: how its mesh and its textures were made."""
    vid = variant["variantId"]
    rec = lib.pipeline.get(vid)
    origin = {"library_species": sp["speciesId"], "library_variant": vid}
    if rec:
        origin["mesh"] = ("branch skeleton grown in a tree-growing tool (%s), exported as a semantic branch graph and "
                          "meshed with LODs by the game's own tree pipeline" % rec["source"].get("sourceKind", "grove"))
        texts = set()
        cm = rec.get("canonicalMaterials", {})
        sources = [cm.get("barkSource")] + list(cm.get("leafVariantSources") or [])
        for s in sources:
            if not s:
                continue
            if s.startswith("Assets/"):
                p = os.path.join(lib.root, s.replace("/", os.sep))
            else:
                # A path outside the game (the owner's own pictures folder): no record of how it was made.
                texts.add("pictures supplied by the owner from their own picture folder; how they were made is not "
                          "recorded")
                continue
            o, bad = _sidecar_origin(p)
            if bad:
                return origin, bad
            texts.add(o or "picture in the game's authoring folder; how it was made is not recorded")
        origin["textures"] = sorted(texts)
        return origin, None
    cfg = lib.species_config(sp["speciesId"])
    origin["mesh"] = "procedural cards and stems placed by the game's own plant-library generator"
    prompts = cfg.get("texturePrompts", {}).get("materials", {})
    texts = set()
    for key, m in sorted(cfg.get("materials", {}).items()):
        tex = m.get("texture", "")
        p = os.path.join(lib.demo, tex.replace("/", os.sep))
        o, bad = _sidecar_origin(p)
        if bad:
            return origin, bad
        state = lib.ledger.get(tex, "")
        if o:
            texts.add(o)
        elif state == "promoted":
            texts.add("generated by an image model (direct OpenAI image API) from a written prompt")
        elif key in prompts:
            texts.add("generated by an image model from a written prompt (prompt kept in the species record)")
        else:
            texts.add("made in the game's plant-library tool; no prompt or source is recorded")
    origin["textures"] = sorted(texts)
    return origin, None


# --- meshes -----------------------------------------------------------------------------------------------------------

def read_meshbin(path):
    b = open(path, "rb").read()
    magic, ver, sc, flags = struct.unpack_from("<4I", b, 0)
    if magic != 0x504C4D42 or ver != 2:
        fail("%s: not plant-meshbin-v2" % path)
    polys = struct.unpack_from("<I", b, 40)[0]
    surfaces = []
    for s in range(sc):
        mi, vc, ic, po, no, uo, co, io, nvc, bo = struct.unpack_from("<10I", b, 48 + 40 * s)
        pos = np.frombuffer(b, np.float32, vc * 3, po).reshape(-1, 3)
        nrm = np.frombuffer(b, np.float32, vc * 3, no).reshape(-1, 3) if no else np.tile([0, 1, 0], (vc, 1))
        uv = np.frombuffer(b, np.float32, vc * 2, uo).reshape(-1, 2).copy()
        uv[:, 1] = 1.0 - uv[:, 1]
        col = np.frombuffer(b, np.float32, vc * 4, co).reshape(-1, 4)
        idx = np.frombuffer(b, np.uint32, ic, io).copy()
        # Godot's front face is clockwise seen from the front: the face's right-handed cross product points away
        # from its normal. The tree pipeline writes that; the plant-library generator (patches, bramble, gorse)
        # writes the other way, which culls an opaque cane's outside and turns a card's lit side away. Each
        # surface is put the engine's way round by its vertex normals.
        if ic >= 3:
            t = idx.reshape(-1, 3)
            fn = np.cross(pos[t[:, 1]] - pos[t[:, 0]], pos[t[:, 2]] - pos[t[:, 0]])
            if ((fn * nrm[t].sum(1)).sum(1) > 0).mean() > 0.5:
                t[:, [1, 2]] = t[:, [2, 1]]
        surfaces.append({"material": mi, "pos": pos, "nrm": nrm, "uv": uv, "col": col, "idx": idx})
    return surfaces, polys


def card_random(idx, vc, salt):
    """A random byte per connected card (vertices of one card share it), stable for the same mesh."""
    if vc == 0:
        return np.zeros(0, np.uint8)
    tri = idx.reshape(-1, 3).astype(np.int64)
    rows = np.concatenate([tri[:, 0], tri[:, 1]])
    cols = np.concatenate([tri[:, 1], tri[:, 2]])
    g = coo_matrix((np.ones(len(rows), np.int8), (rows, cols)), shape=(vc, vc))
    _, labels = connected_components(g, directed=False)
    h = (labels.astype(np.uint64) * np.uint64(2654435761) + np.uint64(salt)) & np.uint64(0xFFFFFFFF)
    h ^= h >> np.uint64(15)
    h = (h * np.uint64(2246822519)) & np.uint64(0xFFFFFFFF)
    h ^= h >> np.uint64(13)
    return (h & np.uint64(255)).astype(np.uint8)


def shade_normals(merged, slots, kind, family):
    """Leaf and flower normals for lighting a crown as a whole: a tree's or shrub's cards lean their normals out from
    the crown's centre (an ellipsoid round the leaves), a patch's lean up. Card normals alone light a crown as a
    scatter of dark and bright flakes, darker than its impostor, whose baked normals are the crown's."""
    leafy = [si for si in merged if slots[si]["role"] in ("leaf", "flower")]
    if not leafy:
        return
    if family == "MixedCardPatch" or kind in ("grass", "herb", "flower", "crop", "litter"):
        for si in leafy:
            for s, _ in merged[si]:
                # A ground card facing down is turned over (normal and winding) so its lit side is up.
                down = s["nrm"][:, 1] < -0.3
                if down.any():
                    s["nrm"] = np.where(down[:, None], -s["nrm"], s["nrm"])
                    t = s["idx"].reshape(-1, 3)
                    flip = down[t].all(1)
                    t[flip] = t[flip][:, [0, 2, 1]]
                n = s["nrm"] * 0.5 + np.array([0.0, 0.5, 0.0])
                s["nrm"] = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
        return
    pts = np.concatenate([s["pos"] for si in leafy for s, _ in merged[si]])
    lo, hi = pts.min(0), pts.max(0)
    c = (lo + hi) * 0.5
    half = np.maximum((hi - lo) * 0.5, 0.05)
    for si in leafy:
        for s, _ in merged[si]:
            out = (s["pos"] - c) / half
            out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
            nn = s["nrm"] / np.maximum(np.linalg.norm(s["nrm"], axis=1, keepdims=True), 1e-6)
            n = nn * 0.35 + out * 0.65
            s["nrm"] = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)


PRINTABLE = re.compile(rb"[\x20-\x7e]{6,}")
LOOKS_PERSONAL = re.compile(rb"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}|/home/|/Users/|Users\\")


def looks_personal(data):
    return any(LOOKS_PERSONAL.search(m.group(0)) for m in PRINTABLE.finditer(data))


def write_fmesh(path, surfaces):
    payload = bytearray()
    lo = np.array([np.inf] * 3)
    hi = -lo
    for s in surfaces:
        vc = len(s["pos"])
        payload += struct.pack("<3I", s["slot"], vc, len(s["idx"]))
        payload += s["pos"].astype("<f4").tobytes()
        payload += s["nrm"].astype("<f4").tobytes()
        payload += s["uv"].astype("<f4").tobytes()
        payload += s["custom"].astype(np.uint8).tobytes()
        payload += s["idx"].astype("<u4").tobytes()
        if vc:
            lo = np.minimum(lo, s["pos"].min(0))
            hi = np.maximum(hi, s["pos"].max(0))
    # tools/privacy-check.sh reads binary files as runs of printable bytes; packed data can by chance hold one that
    # looks like an e-mail address or a home path. Another compression level packs it differently.
    for level in (9, 8, 7, 6, 5, 4, 3, 2, 1):
        packed = zlib.compress(bytes(payload), level)
        if not looks_personal(packed):
            break
        print("  %s: a run of bytes looks like personal data; packing again" % os.path.basename(path))
    head = b"FMSH" + struct.pack("<4I", 1, len(surfaces), len(payload), len(packed))
    head += struct.pack("<6f", *lo, *hi)
    with open(path, "wb") as f:
        f.write(head + packed)
    return [round(float(v), 4) for v in lo], [round(float(v), 4) for v in hi]


# --- textures ---------------------------------------------------------------------------------------------------------

def srgb_to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def bleed(rgb, alpha, iterations=24):
    """Transparent texels take the colour of their nearest covered neighbours (then the mean), so filtering and the
    mip levels do not pull a dark or bright fringe into the cut-out's edge."""
    known = alpha > 0.02
    rgb = rgb.copy()
    if known.all():
        return rgb
    if not known.any():
        return rgb
    mean = rgb[known].mean(0)
    acc = rgb * known[..., None]
    cnt = known.astype(np.float32)
    for _ in range(iterations):
        if known.all():
            break
        s = np.zeros_like(acc)
        n = np.zeros_like(cnt)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
            s += np.roll(np.roll(acc, dy, 0), dx, 1)
            n += np.roll(np.roll(cnt, dy, 0), dx, 1)
        grow = (~known) & (n > 0)
        acc[grow] = s[grow] / n[grow][:, None]
        cnt[grow] = 1.0
        known = known | grow
    acc[~known] = mean
    rgb[~(alpha > 0.02)] = acc[~(alpha > 0.02)]
    return rgb


def remap_alpha(a, cutoff):
    """The library's cut-off becomes 0.5 (what the app's shaders test), keeping the soft ramp either side."""
    c = min(max(cutoff, 0.002), 0.95)
    return np.where(a < c, 0.5 * a / c, 0.5 + 0.5 * (a - c) / (1.0 - c))


def halve(img):
    # The engine's mip sizes: each side halved and rounded down, at least 1 (5 -> 2, not 3).
    h, w = img.shape[:2]
    img = np.concatenate([img, img], 0) if h == 1 else img[:2 * (h // 2)]
    img = np.concatenate([img, img], 1) if w == 1 else img[:, :2 * (w // 2)]
    return 0.25 * (img[0::2, 0::2] + img[1::2, 0::2] + img[0::2, 1::2] + img[1::2, 1::2])


def coverage_scale(alpha, target, cut=0.5):
    """The scale that makes alpha's share above `cut` equal `target` (Castano's coverage-preserving mips)."""
    if target <= 0.0:
        return 1.0
    lo, hi = 0.0, 8.0
    for _ in range(24):
        mid = 0.5 * (lo + hi)
        if (np.clip(alpha * mid, 0, 1) > cut).mean() < target:
            lo = mid
        else:
            hi = mid
    return 0.5 * (lo + hi)


def mip_chain(rgba, colour, cutout):
    """Every level down to 1 x 1 as uint8 RGBA. colour: RGB is sRGB (filtered in linear light, weighted by alpha)."""
    rgba = rgba.astype(np.float32) / 255.0
    rgb, a = rgba[..., :3], rgba[..., 3]
    if colour:
        rgb = srgb_to_linear(rgb)
    target = (a > 0.5).mean() if cutout else None
    levels = []
    cur_rgb, cur_a = rgb, a
    while True:
        out_rgb = linear_to_srgb(cur_rgb) if colour else cur_rgb
        lvl = np.dstack([out_rgb, cur_a])
        levels.append(np.round(np.clip(lvl, 0, 1) * 255).astype(np.uint8))
        h, w = cur_a.shape
        if h == 1 and w == 1:
            break
        # Alpha-weighted colour, with the plain mean where a block has no cover (the bled colour).
        wgt = cur_a[..., None] + 1e-4
        nrgb = halve(cur_rgb * wgt) / halve(wgt)
        na = halve(cur_a[..., None])[..., 0]
        if cutout and target is not None:
            na = np.clip(na * coverage_scale(na, target), 0.0, 1.0)
        cur_rgb, cur_a = nrgb, na
    return levels


class Packer:
    def __init__(self, path, effort, work):
        self.path = path
        self.effort = effort
        self.work = work

    def pack(self, levels, kind, block, out_path):
        raw = os.path.join(self.work, os.path.basename(out_path) + ".rgba")
        with open(raw, "wb") as f:
            for lvl in levels:
                f.write(lvl.tobytes())
        h, w = levels[0].shape[:2]
        args = [kind, str(block), str(w), str(h), str(len(levels))]
        # A chance run of bytes that looks like personal data (see write_fmesh) goes away at another effort.
        for effort in (self.effort, self.effort - 1, self.effort - 2, self.effort - 3):
            if os.name == "nt":
                cmd = ["wsl", "-e", "bash", "-c", 'exec %s "$@"' % self.path, "flora_pack"] + args + [
                    wsl_path(raw), wsl_path(out_path), str(effort)]
            else:
                cmd = [os.path.expanduser(self.path)] + args + [raw, out_path, str(effort)]
            subprocess.run(cmd, check=True)
            with open(out_path, "rb") as f:
                if not looks_personal(f.read()):
                    break
            print("  %s: a run of bytes looks like personal data; packing again" % os.path.basename(out_path))
        os.remove(raw)


# --- the export -------------------------------------------------------------------------------------------------------

def slot_key(mat):
    """Surfaces that can share one draw: the same texture and cut-out mode (leaf and dead-leaf cards)."""
    cut = mat["alphaMode"] == "mask"
    return (mat.get("baseColorTexture") or mat.get("baseColor"), cut, bool(mat.get("doubleSided")))


def role_of(mat):
    sm = mat.get("sourceMaterialId", "")
    wm = mat.get("windMode", "")
    if sm == "tree_bark" or (mat["alphaMode"] != "mask" and wm == "wood"):
        return "bark"
    if sm == "tree_cross":
        return "twigs"
    if wm == "flower" or mat.get("textureClass") == "flower":
        return "flower"
    return "leaf"


def phenology_of(sp):
    ph = sp.get("phenology")
    if not ph:
        return None
    out = {"habit": ph.get("habit", "")}
    fol = ph.get("foliage")
    if fol:
        for k in ("budBurst", "fullLeaf", "autumnStart", "leafFallStart", "bare"):
            out[re.sub(r"([A-Z])", r"_\1", k).lower()] = fol.get(k)
        out["spring_tint"] = RAMPS.get(fol.get("springTint", ""), [(0.0, "#97AE4F")])[0][1].lower()
        ramp = RAMPS.get(fol.get("autumnRamp", ""), RAMPS["oak_autumn"])
        out["autumn_ramp"] = [[t, c.lower()] for t, c in ramp]
    out["jitter_days"] = ph.get("timingJitterDays", 0)
    return out


def find_impostor(lib, variant, kind):
    imp = variant.get("impostor")
    if not imp:
        return None
    tiers = imp.get("tiers", {}).get("mainProfiles", [])
    want = None
    for t in tiers:
        if t.get("state") == "leaf_on" and t["tierId"] == TREE_TIER:
            want = t
    if want is None:
        for t in tiers:
            if t.get("state") == "leaf_on":
                want = t
                break
    if want is None:
        return None
    # A species' own page (the newest bake) before a shared page that may hold an older one.
    found = [(m, tile) for m, tile in lib.atlas_tiles().get(want["tileId"], [])
             if m.get("baseTierId") == want["tierId"] and tile.get("state") == "leaf_on"]
    found.sort(key=lambda mt: (mt[0].get("pageScope") != "species", mt[0]["_file"]))
    if found:
        m, tile = found[0]
        return {"manifest": m, "tile": tile, "bounds": imp["boundsM"], "tier": want["tierId"]}
    return None


def export_impostor(lib, found, out_dir, stem, packer, decoded):
    m, tile = found["manifest"], found["tile"]
    comp = m.get("compressed", {})
    adir = os.path.join(lib.lib, "atlases")
    out = {}
    for channel in ("albedo", "normal"):
        name = comp.get(channel + "Atlas")
        if not name:
            continue
        if name not in decoded:
            im = Image.open(os.path.join(adir, name))
            im.load()
            if len(decoded) >= 3:
                decoded.pop(next(iter(decoded)))
            decoded[name] = np.asarray(im.convert("RGBA"))
        page = decoded[name]
        x, y, s = tile["x"], tile["y"], tile["size"]
        cell = np.ascontiguousarray(page[y:y + s, x:x + s])
        rel = "impostors/%s_%s.mtex" % (stem, channel)
        if channel == "albedo":
            levels = mip_chain(cell, colour=True, cutout=True)
            packer.pack(levels, "colour", 4, os.path.join(out_dir, rel))
            out["albedo"] = rel
            out["coverage"] = round(float((cell[..., 3] > 127).mean()), 4)
        else:
            levels = mip_chain(cell, colour=False, cutout=False)
            packer.pack(levels, "data", 8, os.path.join(out_dir, rel))
            out["normal"] = rel
    b = found["bounds"]
    mode = m.get("mode")
    out.update({"mode": "hemi_octa" if mode == "hemi_octa" else "elevation4", "frames": m.get("frameGridSize"),
                "frame_pixels": m.get("framePixels"), "size": round(float(b["width"]), 3),
                "center_y": round(float(b["centerY"]), 3), "tier": found["tier"],
                "normal_space": m.get("normalSpace"), "normal_alpha": "canopy_occlusion"})
    return out


def export_entry(lib, entry, out_dir, packer, textures_done, decoded, report):
    sp = lib.species(entry["species"])
    variant = sp["variants"][entry["variant"]]
    origin, bad = provenance(lib, entry, sp, variant)
    if bad:
        report["excluded"].append({"id": entry["id"], "species": entry["species"], "why": bad})
        print("  left out: %s" % bad)
        return None
    mats = sp["renderMaterials"]
    # Slots: one material each in the app.
    slots, slot_of = [], {}
    for m in mats:
        k = slot_key(m)
        if k not in slot_of:
            slot_of[k] = len(slots)
            slots.append({"key": k, "materials": [m]})
        else:
            slots[slot_of[k]]["materials"].append(m)
    out_slots = []
    for i, s in enumerate(slots):
        m0 = s["materials"][0]
        cut = m0["alphaMode"] == "mask"
        roles = sorted(set(role_of(m) for m in s["materials"]))
        slot = {"role": roles[0] if len(roles) == 1 else "leaf", "cutout": cut,
                "double_sided": bool(m0.get("doubleSided")), "wind": m0.get("windMode", "leaf")}
        dead = [m for m in s["materials"] if m.get("sourceMaterialId") == "tree_leaf_dead"]
        if dead:
            slot["dead_tint"] = dead[0].get("baseColor", "#8c7753").lower()
        tex = m0.get("baseColorTexture")
        if tex:
            src = lib.texture_path(tex)
            stem = os.path.splitext(os.path.basename(src))[0]
            stem = re.sub(r"_rgba__\w+_\d+$", "", stem) + ("_cut" if cut else "")
            rel = "textures/%s.mtex" % stem
            if rel not in textures_done:
                im = np.asarray(Image.open(src).convert("RGBA")).copy()
                if cut:
                    a = remap_alpha(im[..., 3].astype(np.float32) / 255.0, float(m0.get("alphaCutoff", 0.5)))
                    rgb = bleed(im[..., :3].astype(np.float32), a)
                    im = np.dstack([rgb, a * 255.0]).round().clip(0, 255).astype(np.uint8)
                levels = mip_chain(im, colour=True, cutout=cut)
                packer.pack(levels, "colour", 4 if cut else 8, os.path.join(out_dir, rel))
                textures_done[rel] = {"width": im.shape[1], "height": im.shape[0],
                                      "block": 4 if cut else 8, "source": os.path.basename(src)}
            slot["texture"] = rel
        else:
            slot["colour"] = m0.get("baseColor", "#808080").lower()
        out_slots.append(slot)
    # LODs.
    lods = []
    for lod in variant["lods"]:
        surfaces, polys = read_meshbin(os.path.join(lib.lib, "species", sp["speciesId"],
                                                    lod["meshFile"].replace("/", os.sep)))
        merged = {}
        for s in surfaces:
            m = mats[s["material"]]
            si = slot_of[slot_key(m)]
            vc = len(s["pos"])
            col = np.clip(s["col"], 0.0, 1.0)
            custom = np.zeros((vc, 4), np.uint8)
            custom[:, 0] = np.round(col[:, 0] * 255)
            custom[:, 1] = np.round(col[:, 1] * 255)
            custom[:, 2] = card_random(s["idx"], vc, s["material"] * 7919 + 17)
            custom[:, 3] = 255 if m.get("sourceMaterialId") == "tree_leaf_dead" else 0
            merged.setdefault(si, []).append((s, custom))
        shade_normals(merged, out_slots, entry["kind"], sp.get("scaffoldFamily", ""))
        out_surfaces = []
        for si in sorted(merged):
            parts = merged[si]
            base = 0
            pos, nrm, uv, cus, idx = [], [], [], [], []
            for s, custom in parts:
                pos.append(s["pos"]); nrm.append(s["nrm"]); uv.append(s["uv"]); cus.append(custom)
                idx.append(s["idx"].astype(np.int64) + base)
                base += len(s["pos"])
            out_surfaces.append({"slot": si, "pos": np.concatenate(pos), "nrm": np.concatenate(nrm),
                                 "uv": np.concatenate(uv), "custom": np.concatenate(cus), "idx": np.concatenate(idx)})
        rel = "meshes/%s_lod%d.fmesh" % (entry["id"], lod["lod"])
        lo, hi = write_fmesh(os.path.join(out_dir, rel), out_surfaces)
        lods.append({"mesh": rel, "triangles": int(sum(len(s["idx"]) for s in out_surfaces) // 3),
                     "surfaces": [s["slot"] for s in out_surfaces], "aabb": [lo, hi],
                     "_leaf": int(sum(len(s["idx"]) for s in out_surfaces
                                      if out_slots[s["slot"]]["role"] in ("leaf", "flower")) // 3)})
        if lods[-1]["triangles"] != polys:
            fail("%s lod%d: %d triangles, the file says %d" % (entry["id"], lod["lod"], lods[-1]["triangles"], polys))
    b = variant["bounds"]
    size = [round(float(b["size"][k]), 3) for k in "xyz"]
    imp = find_impostor(lib, variant, entry["kind"])
    impostor = export_impostor(lib, imp, out_dir, entry["id"], packer, decoded) if imp else None
    # Distances: the impostor where its frame's texels meet the headset's pixels; mesh LODs at shares of that.
    if impostor:
        d_imp = impostor["size"] * PIXELS_PER_RADIAN / float(impostor["frame_pixels"])
    else:
        d_imp = max(size) * PIXELS_PER_RADIAN / 96.0
    if entry["kind"] == "tree":
        d_imp = max(d_imp, 60.0)
    leaf0 = lods[0].pop("_leaf")
    for i, l in enumerate(lods):
        l["max_distance"] = round(d_imp * LOD_SHARE[i], 1)
        leaf = l.pop("_leaf", leaf0)
        # A LOD that has dropped its leaves (the library's bramble keeps only its canes from LOD2) is never
        # chosen: its range closes up and the impostor starts after the last leafy one.
        if i > 0 and impostor and leaf0 > 0 and leaf < 0.1 * leaf0:
            l["max_distance"] = lods[i - 1]["max_distance"]
            l["leafless"] = True
    if impostor:
        # Trees and hedges stay to the view's end; low plants give way to the ground's colour.
        far = 3000.0 if entry["kind"] in ("tree", "hedge") else (d_imp * 8.0 if entry["kind"] in ("shrub", "scrub")
                                                                  else d_imp * 3.0)
        impostor["max_distance"] = round(far, 1)
    rec = {"id": entry["id"], "name": entry.get("name", entry["id"]), "kind": entry["kind"], "wind": entry["wind"],
           "size": size, "base_y": round(float(b["min"]["y"]), 3),
           "summary_colour": variant.get("summaryColor", "#607040").lower(),
           "ground_tint": sp.get("runtime", {}).get("superLodGroundTint", "").lower(),
           "slots": out_slots, "lods": lods, "impostor": impostor, "season": phenology_of(sp), "origin": origin}
    if entry.get("wet_ground"):
        rec["wet_ground"] = True
    return rec


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--library", default=os.environ.get("FLORA_LIBRARY", ""), help="the game project's folder")
    ap.add_argument("--set", default=os.path.join(HERE, "m1_set.json"))
    ap.add_argument("--out", default=DEFAULT_OUT)
    ap.add_argument("--packer", default="~/src/flora_pack/flora_pack")
    ap.add_argument("--only", default="")
    ap.add_argument("--effort", type=float, default=98.0)
    args = ap.parse_args()
    if not args.library:
        fail("give --library (or FLORA_LIBRARY)")
    lib = Library(os.path.abspath(args.library))
    entries = load_json(args.set)["entries"]
    only = set(filter(None, args.only.split(",")))
    out_dir = os.path.abspath(args.out)
    manifest_path = os.path.join(out_dir, "flora.json")
    old = {}
    if only and os.path.isfile(manifest_path):
        old = {s["id"]: s for s in load_json(manifest_path).get("species", [])}
    elif os.path.isdir(out_dir):
        for sub in ("meshes", "textures", "impostors"):
            shutil.rmtree(os.path.join(out_dir, sub), ignore_errors=True)
    for sub in ("meshes", "textures", "impostors"):
        os.makedirs(os.path.join(out_dir, sub), exist_ok=True)
    work = tempfile.mkdtemp(prefix="flora_")
    packer = Packer(args.packer, args.effort, work)
    report = {"excluded": []}
    textures_done = {}
    decoded = {}
    species = []
    try:
        for e in entries:
            if only and e["id"] not in only:
                if e["id"] in old:
                    species.append(old[e["id"]])
                continue
            print("%s (%s v%d)" % (e["id"], e["species"], e["variant"]))
            rec = export_entry(lib, e, out_dir, packer, textures_done, decoded, report)
            if rec:
                species.append(rec)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    manifest = {"version": 1, "format": "flora-v1",
                "about": "Plants from the owner's own plant library (their game), exported by tools/flora/export_flora.py. "
                         "docs/environments/flora.md.",
                "licence": "CC0 1.0 (the owner's own work)",
                "pixels_per_radian": PIXELS_PER_RADIAN, "lod_share": LOD_SHARE,
                "species": species, "excluded": report["excluded"]}
    with open(manifest_path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)
        f.write("\n")
    total = 0
    biggest = (0, "")
    for root, _, files in os.walk(out_dir):
        for n in files:
            p = os.path.join(root, n)
            sz = os.path.getsize(p)
            total += sz
            biggest = max(biggest, (sz, n))
    print("%d plants, %d left out; %.1f MB in all, biggest file %s (%.1f MB)" % (
        len(species), len(report["excluded"]), total / 1e6, biggest[1], biggest[0] / 1e6))


if __name__ == "__main__":
    main()
