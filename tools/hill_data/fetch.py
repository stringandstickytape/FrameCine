#!/usr/bin/env python3
"""Fetches the open map data that tools/hill_route bakes a route from, for any box of the world.

  python tools/hill_data/fetch.py NAME SOUTH WEST NORTH EAST --out FOLDER [--cache FOLDER] [--only heights,colour,map]

Writes into --out (a folder outside the repository; none of this data is committed):

  NAME-30m-geo.tif             30 m bare-earth heights: float32 metres, 256 x 256 tiles, Deflate with the horizontal
                               predictor, degrees (EPSG:4326), NaN where there is no land.
                               From GEDTM30 v1.2 (Ho and Hengl 2025, OpenGeoHub, CC BY 4.0,
                               https://doi.org/10.5281/zenodo.14900181).
  NAME-30m-geo.surroundcolour  the land's colour on a 3 arc-second grid ("ATLASCLR": a 64-byte header, then BC1
                               blocks). From the Sentinel-2 yearly composite of ESA WorldCover 2021 v200 (ESA / VITO,
                               CC BY 4.0, https://esa-worldcover.org; contains modified Copernicus Sentinel data
                               (2021) processed by ESA WorldCover consortium).
  NAME.osm                     OpenStreetMap's nodes, ways and relations in the box, as XML (ODbL 1.0,
                               https://www.openstreetmap.org/copyright), from the Overpass API.

All three sources are read with plain HTTP. The heights and the colour come by byte-range requests: only the tiles
the box touches, and for the colour only the reduced copy (a quarter of the full size on each side) that each source
file carries, so a box of half a degree is tens of megabytes, not gigabytes. Needs Python 3.9+ and numpy.

The box is in whole degrees and decimals (south west north east); it is widened to whole 3 arc-second cells, and
to whole BC1 blocks for the colour. Give the baker's box (the route's MinLat ... MaxLon) or a little more.
"""
import argparse
import concurrent.futures
import math
import struct
import sys
import tempfile
import time
import urllib.parse
import urllib.request
import zlib
from pathlib import Path

import numpy as np

AGENT = "hill-data-fetch/1 (open map data for a route bake)"
HEIGHTS_URL = ("https://s3.opengeohub.org/global/dtm/v1.2/"
               "gedtm_rf_m_30m_s_20060101_20151231_go_epsg.4326.3855_v1.2.tif")
COLOUR_BUCKET = "https://esa-worldcover-s2.s3.eu-central-1.amazonaws.com/"
# Tried in turn: the main server answers 502 or 504 when it is busy.
OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter",
            "https://overpass.kumi.systems/api/interpreter"]
OUT_TILE = 256
WORKERS = 4
# Reflectance times this, before the sRGB curve: the value the British files were made with.
EXPOSURE = 3.0
# The colour source's reduced copy that is read: 2 is a quarter size, 3000 pixels a degree (1.2 arc-seconds).
COLOUR_LEVEL = 2
TYPES = {1: ("B", 1), 2: ("B", 1), 3: ("H", 2), 4: ("I", 4), 7: ("B", 1), 12: ("d", 8), 16: ("Q", 8)}


def http_range(url, start, length):
    request = urllib.request.Request(url, headers={"Range": "bytes=%d-%d" % (start, start + length - 1),
                                                   "User-Agent": AGENT})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(request, timeout=180) as response:
                if response.status != 206:
                    raise IOError("range request returned HTTP %d" % response.status)
                data = response.read()
            if len(data) != length:
                raise IOError("range request returned %d bytes, not %d" % (len(data), length))
            return data
        except (IOError, OSError) as e:
            if attempt == 3:
                raise
            print("  retry after: %s" % e, flush=True)
            time.sleep(3 + 5 * attempt)


class RemoteTiff:
    """One image (IFD) of a remote tiled TIFF or BigTIFF, read by byte ranges; fetched tiles are kept in `cache`."""

    def __init__(self, url, cache, key, level=0):
        self.url, self.cache, self.key = url, cache, key
        head = http_range(url, 0, 16)
        self.big = head[:4] == b"II+\x00"
        if not self.big and head[:4] != b"II*\x00":
            raise ValueError("%s is not a little-endian TIFF" % url)
        ifd = struct.unpack("<Q", head[8:16])[0] if self.big else struct.unpack("<I", head[4:8])[0]
        for _ in range(level + 1):
            self.tags, following = self._ifd(ifd)
            ifd = following
        self.width, self.height = self.scalar(256), self.scalar(257)
        self.tile_w, self.tile_h = self.scalar(322), self.scalar(323)
        self.across = (self.width + self.tile_w - 1) // self.tile_w
        self.samples = self.scalar(277) if 277 in self.tags else 1
        self.bits = self.scalar(258)
        if self.scalar(259) != 8 or self.scalar(317) != 2:
            raise ValueError("%s: not Deflate with the horizontal predictor" % url)

    def _ifd(self, at):
        if self.big:
            count = struct.unpack("<Q", http_range(self.url, at, 8))[0]
            raw = http_range(self.url, at + 8, count * 20 + 8)
            size, head, value = 20, "<HHQ", 12
        else:
            count = struct.unpack("<H", http_range(self.url, at, 2))[0]
            raw = http_range(self.url, at + 2, count * 12 + 4)
            size, head, value = 12, "<HHI", 8
        tags = {}
        for i in range(count):
            tag, typ, n = struct.unpack(head, raw[i * size:i * size + value])
            tags[tag] = (typ, n, raw[i * size + value:(i + 1) * size])
        following = struct.unpack("<Q" if self.big else "<I", raw[count * size:])[0]
        return tags, following

    def _values(self, tag, first=0, n=None):
        typ, count, inline = self.tags[tag]
        fmt, size = TYPES[typ]
        n = count - first if n is None else n
        room = 8 if self.big else 4
        if count * size <= room:
            raw = inline[first * size:(first + n) * size]
        else:
            at = struct.unpack("<Q" if self.big else "<I", inline)[0]
            raw = http_range(self.url, at + first * size, n * size)
        return struct.unpack("<" + fmt * n, raw)

    def scalar(self, tag):
        return self._values(tag, 0, 1)[0]

    def array(self, tag):
        return self._values(tag)

    def tile_ranges(self, tx0, tx1, ty0, ty1):
        """[(tx, ty, offset, length)] of the tiles of a block."""
        jobs = []
        for ty in range(ty0, ty1 + 1):
            start = ty * self.across + tx0
            offs = self._values(324, start, tx1 - tx0 + 1)
            lens = self._values(325, start, tx1 - tx0 + 1)
            jobs += [(tx0 + i, ty, offs[i], lens[i]) for i in range(len(offs))]
        return jobs

    def path(self, tx, ty):
        return self.cache / ("%s_%d_%d.deflate" % (self.key, ty, tx))

    def fetch(self, tx, ty, offset, length):
        path = self.path(tx, ty)
        if path.exists() and path.stat().st_size == length:
            return 0
        part = path.with_suffix(".part")
        part.write_bytes(http_range(self.url, offset, length))
        part.replace(path)
        return length

    def fetch_all(self, jobs, what):
        total = sum(j[3] for j in jobs)
        print("%s: %d tiles, %.1f MB" % (what, len(jobs), total / 1e6), flush=True)
        got = 0
        with concurrent.futures.ThreadPoolExecutor(WORKERS) as pool:
            for future in concurrent.futures.as_completed([pool.submit(self.fetch, *j) for j in jobs]):
                got += future.result()
        return got

    def decode(self, tx, ty, dtype):
        raw = zlib.decompress(self.path(tx, ty).read_bytes())
        tile = np.frombuffer(raw, dtype).reshape(self.tile_h, self.tile_w, self.samples)
        return np.cumsum(tile, axis=1, dtype=dtype)  # the horizontal predictor (it wraps)


# --- Heights --------------------------------------------------------------------------------------------------------

def write_geotiff(path, name, west_as, north_as, width, height, image):
    """A classic little-endian tiled GeoTIFF of float32, 1 arc-second pixels."""
    across = (width + OUT_TILE - 1) // OUT_TILE
    down = (height + OUT_TILE - 1) // OUT_TILE
    padded = np.full((down * OUT_TILE, across * OUT_TILE), np.nan, dtype="<f4")
    padded[:height, :width] = image
    offsets, counts = [], []
    with open(path, "wb") as f:
        f.write(b"II*\x00\x00\x00\x00\x00")
        for ty in range(down):
            for tx in range(across):
                tile = np.ascontiguousarray(padded[ty * OUT_TILE:(ty + 1) * OUT_TILE, tx * OUT_TILE:(tx + 1) * OUT_TILE])
                words = tile.view("<u4")
                diff = np.empty_like(words)
                diff[:, 0] = words[:, 0]
                diff[:, 1:] = words[:, 1:] - words[:, :-1]
                payload = zlib.compress(diff.tobytes(), 6)
                offsets.append(f.tell())
                counts.append(len(payload))
                f.write(payload)
        description = ("GEDTM30 v1.2 (Ho and Hengl 2025, OpenGeoHub, CC-BY 4.0, https://doi.org/10.5281/zenodo.14900181); "
                       "box %s; source %s\0" % (name, HEIGHTS_URL)).encode()
        geo_keys = [1, 1, 0, 3, 1024, 0, 1, 2, 1025, 0, 1, 1, 2048, 0, 1, 4326]
        entries = [
            (256, 4, [width]), (257, 4, [height]), (258, 3, [32]), (259, 3, [8]), (262, 3, [1]),
            (270, 2, description), (277, 3, [1]), (284, 3, [1]), (317, 3, [2]), (322, 3, [OUT_TILE]),
            (323, 3, [OUT_TILE]), (324, 4, offsets), (325, 4, counts), (339, 3, [3]),
            (33550, 12, [1 / 3600, 1 / 3600, 0.0]),
            (33922, 12, [0.0, 0.0, 0.0, west_as / 3600, north_as / 3600, 0.0]),
            (34735, 3, geo_keys), (42113, 2, b"nan\0"),
        ]
        blobs = []
        for tag, typ, values in entries:
            raw = values if typ == 2 else struct.pack("<" + TYPES[typ][0] * len(values), *values)
            blobs.append((tag, typ, len(values), raw))
        ifd_at = f.tell() + (f.tell() & 1)
        data_at = ifd_at + 2 + len(blobs) * 12 + 4
        ifd = bytearray(struct.pack("<H", len(blobs)))
        extra = bytearray()
        for tag, typ, n, raw in blobs:
            if len(raw) <= 4:
                ifd += struct.pack("<HHI", tag, typ, n) + raw.ljust(4, b"\0")
            else:
                ifd += struct.pack("<HHII", tag, typ, n, data_at + len(extra))
                extra += raw + (b"\0" if len(raw) & 1 else b"")
        ifd += struct.pack("<I", 0)
        f.write(b"\0" * (ifd_at - f.tell()))
        f.write(ifd)
        f.write(extra)
        f.seek(4)
        f.write(struct.pack("<I", ifd_at))


def heights(name, box, out, cache):
    south, west, north, east = box
    src = RemoteTiff(HEIGHTS_URL, cache, "gedtm30_v1.2")
    if src.bits != 32 or src.scalar(339) != 3:
        raise ValueError("GEDTM30 is not float32")
    pixel, tie = src.array(33550), src.array(33922)
    if abs(pixel[0] * 3600 - 1) > 1e-9 or abs(pixel[1] * 3600 - 1) > 1e-9 or tie[0] or tie[1]:
        raise ValueError("GEDTM30 is not 1 arc-second pixels from its top-left corner")
    # The source's edges are on half arc-seconds, so its sample centres are on whole arc-seconds.
    src_west, src_north = round(tie[3] * 3600 * 2) / 2, round(tie[4] * 3600 * 2) / 2
    col0 = int(math.floor(west * 3600 - src_west))
    row0 = int(math.floor(src_north - north * 3600))
    width = int(math.ceil(east * 3600 - src_west)) - col0
    height = int(math.ceil(src_north - south * 3600)) - row0
    tx0, tx1 = col0 // src.tile_w, (col0 + width - 1) // src.tile_w
    ty0, ty1 = row0 // src.tile_h, (row0 + height - 1) // src.tile_h
    got = src.fetch_all(src.tile_ranges(tx0, tx1, ty0, ty1), "heights")
    image = np.empty((height, width), dtype="<f4")
    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            tile = src.decode(tx, ty, np.dtype("<u4"))[..., 0].view("<f4").copy()
            tile[tile > 1e38] = np.nan  # the source's "no land"
            sx0, sx1 = max(col0, tx * src.tile_w), min(col0 + width, (tx + 1) * src.tile_w)
            sy0, sy1 = max(row0, ty * src.tile_h), min(row0 + height, (ty + 1) * src.tile_h)
            image[sy0 - row0:sy1 - row0, sx0 - col0:sx1 - col0] = \
                tile[sy0 - ty * src.tile_h:sy1 - ty * src.tile_h, sx0 - tx * src.tile_w:sx1 - tx * src.tile_w]
    path = out / (name + "-30m-geo.tif")
    part = path.with_name(path.name + ".part")
    write_geotiff(part, name, src_west + col0, src_north - row0, width, height, image)
    part.replace(path)
    finite = image[np.isfinite(image)]
    print("  %s: %d x %d, %.1f MB, heights %.0f..%.0f m, no land %.1f %%" % (
        path.name, width, height, path.stat().st_size / 1e6, finite.min(), finite.max(),
        100.0 * (image.size - finite.size) / image.size), flush=True)
    return got


# --- Colour ---------------------------------------------------------------------------------------------------------

def corner_name(lat, lon):
    return "%s%02d%s%03d" % ("N" if lat >= 0 else "S", abs(lat), "E" if lon >= 0 else "W", abs(lon))


def colour_url(lat, lon):
    row = "%s%02d" % ("N" if lat >= 0 else "S", abs(lat))
    return COLOUR_BUCKET + "rgbnir/2021/%s/ESA_WorldCover_10m_2021_v200_%s_S2RGBNIR.tif" % (row, corner_name(lat, lon))


def srgb8(linear):
    x = np.clip(linear, 0.0, 1.0)
    x = np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(x, 1 / 2.4) - 0.055)
    return (x * 255.0 + 0.5).astype(np.uint8)


def bc1_encode(rgb):
    """BC1 blocks of an (h, w, 3) uint8 image of whole blocks: two 5:6:5 colours on the block's main axis."""
    h, w = rgb.shape[:2]
    px = rgb.reshape(h // 4, 4, w // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3).astype(np.float32)
    mean = px.mean(axis=1, keepdims=True)
    centred = px - mean
    cov = np.einsum("bki,bkj->bij", centred, centred)
    axis = np.ones((px.shape[0], 3), np.float32)
    for _ in range(6):
        axis = np.einsum("bij,bj->bi", cov, axis)
        norm = np.linalg.norm(axis, axis=1, keepdims=True)
        axis = np.where(norm > 1e-6, axis / np.maximum(norm, 1e-6), np.float32(0.57735))
    t = np.einsum("bki,bi->bk", centred, axis)
    e0 = np.clip(mean[:, 0] + t.max(axis=1, keepdims=True) * axis, 0, 255)
    e1 = np.clip(mean[:, 0] + t.min(axis=1, keepdims=True) * axis, 0, 255)

    def pack(c):
        return ((np.round(c[:, 0] * 31 / 255).astype(np.uint16) << 11)
                | (np.round(c[:, 1] * 63 / 255).astype(np.uint16) << 5) | np.round(c[:, 2] * 31 / 255).astype(np.uint16))

    def unpack(v):
        r, g, b = (v >> 11) & 31, (v >> 5) & 63, v & 31
        return np.stack([(r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2)], axis=1).astype(np.float32)

    c0, c1 = pack(e0), pack(e1)
    swap = c0 < c1  # the four-colour mode needs c0 > c1
    c0, c1 = np.where(swap, c1, c0), np.where(swap, c0, c1)
    p0, p1 = unpack(c0), unpack(c1)
    palette = np.stack([p0, p1, (2 * p0 + p1) / 3, (p0 + 2 * p1) / 3], axis=1)
    index = ((px[:, :, None, :] - palette[:, None, :, :]) ** 2).sum(axis=3).argmin(axis=2).astype(np.uint32)
    index[c0 == c1] = 0
    bits = (index << (2 * np.arange(16, dtype=np.uint32))).sum(axis=1, dtype=np.uint64).astype(np.uint32)
    out = np.empty((px.shape[0], 8), np.uint8)
    out[:, 0:2] = c0.astype("<u2").view(np.uint8).reshape(-1, 2)
    out[:, 2:4] = c1.astype("<u2").view(np.uint8).reshape(-1, 2)
    out[:, 4:8] = bits.astype("<u4").view(np.uint8).reshape(-1, 4)
    return out.tobytes()


def colour(name, box, out, cache):
    south, west, north, east = box
    cells = 1200  # 3 arc-second cells a degree
    c0, r0 = int(math.floor(west * cells)), int(math.floor(-north * cells))  # the first column and row (rows go south)
    width = -(-(int(math.ceil(east * cells)) - c0) // 4) * 4
    height = -(-(int(math.ceil(-south * cells)) - r0) // 4) * 4
    sums = np.zeros((height, width, 3), np.float64)
    counts = np.zeros((height, width), np.int32)
    got = 0
    lat_first, lat_last = math.floor(-(r0 + height) / cells), math.floor((-r0 - 1) / cells)
    for lat in range(lat_first, lat_last + 1):
        for lon in range(math.floor(c0 / cells), math.floor((c0 + width - 1) / cells) + 1):
            url = colour_url(lat, lon)
            try:
                src = RemoteTiff(url, cache, "s2_%s_l%d" % (corner_name(lat, lon), COLOUR_LEVEL), COLOUR_LEVEL)
            except urllib.error.HTTPError as e:
                if e.code in (403, 404):
                    print("colour %s: no tile (open sea)" % corner_name(lat, lon))
                    continue
                raise
            if src.samples != 4 or src.bits != 16:
                raise ValueError("%s: not four 16-bit bands" % url)
            per_deg = src.width  # the level's pixels a degree (the tile is one degree)
            # The level's pixel block that covers the box in this tile.
            x0 = max(0, int(math.floor((west - lon) * per_deg)))
            x1 = min(src.width, int(math.ceil((east - lon) * per_deg)) + 1)
            y0 = max(0, int(math.floor((lat + 1 - north) * per_deg)))
            y1 = min(src.height, int(math.ceil((lat + 1 - south) * per_deg)) + 1)
            if x0 >= x1 or y0 >= y1:
                continue
            tx0, tx1, ty0, ty1 = x0 // src.tile_w, (x1 - 1) // src.tile_w, y0 // src.tile_h, (y1 - 1) // src.tile_h
            got += src.fetch_all(src.tile_ranges(tx0, tx1, ty0, ty1), "colour %s" % corner_name(lat, lon))
            for ty in range(ty0, ty1 + 1):
                for tx in range(tx0, tx1 + 1):
                    tile = src.decode(tx, ty, np.dtype("<u2"))
                    th, tw = min(src.tile_h, src.height - ty * src.tile_h), min(src.tile_w, src.width - tx * src.tile_w)
                    tile = tile[:th, :tw]
                    # Each pixel's centre, as a cell of the output grid.
                    px = (lon + (tx * src.tile_w + np.arange(tw) + 0.5) / per_deg) * cells
                    py = (-(lat + 1) + (ty * src.tile_h + np.arange(th) + 0.5) / per_deg) * cells
                    ci = np.floor(px).astype(np.int64) - c0
                    ri = np.floor(py).astype(np.int64) - r0
                    okx, oky = (ci >= 0) & (ci < width), (ri >= 0) & (ri < height)
                    if not okx.any() or not oky.any():
                        continue
                    block = tile[oky][:, okx]
                    valid = (block[..., :3] != 0).any(axis=2)
                    rr, cc = np.meshgrid(ri[oky], ci[okx], indexing="ij")
                    np.add.at(sums, (rr[valid], cc[valid]), block[..., :3][valid].astype(np.float64))
                    np.add.at(counts, (rr[valid], cc[valid]), 1)
    valid = counts > 0
    if not valid.any():
        raise ValueError("no imaged cell in the box")
    linear = np.zeros(sums.shape, np.float32)
    linear[valid] = (sums[valid] / counts[valid][:, None] / 10000.0 * EXPOSURE).astype(np.float32)
    # A gap (bright snow that the composite left out, open sea): each empty cell takes the mean of its imaged
    # neighbours, ring by ring, so a gap in a snowfield is snow and no cell reads as black.
    known = valid.copy()
    while not known.all():
        acc = np.zeros_like(linear)
        num = np.zeros(known.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            shifted = np.roll(known, (dy, dx), axis=(0, 1))
            moved = np.roll(linear, (dy, dx), axis=(0, 1))
            if dy == 1: shifted[0] = False
            if dy == -1: shifted[-1] = False
            if dx == 1: shifted[:, 0] = False
            if dx == -1: shifted[:, -1] = False
            acc += moved * shifted[..., None]
            num += shifted
        grow = ~known & (num > 0)
        linear[grow] = acc[grow] / num[grow][:, None]
        known |= grow
    path = out / (name + "-30m-geo.surroundcolour")
    header = (b"ATLASCLR" + struct.pack("<iiii", 1, width, height, 1)
              + struct.pack("<dddd", c0 / cells, -r0 / cells, 1 / cells, 1 / cells) + struct.pack("<fi", EXPOSURE, 0))
    part = path.with_name(path.name + ".part")
    with open(part, "wb") as f:
        f.write(header)
        f.write(bc1_encode(srgb8(linear)))
    part.replace(path)
    print("  %s: %d x %d cells, imaged %.1f %%, %.1f MB" % (path.name, width, height, 100.0 * valid.mean(),
                                                           path.stat().st_size / 1e6), flush=True)
    return got


# --- Map ------------------------------------------------------------------------------------------------------------

def osm(name, box, out):
    south, west, north, east = box
    bbox = "%.5f,%.5f,%.5f,%.5f" % (south, west, north, east)
    # Nodes, then ways, then relations, each with its tags: the order the baker reads in.
    query = "[out:xml][timeout:900][maxsize:1073741824];(node(%s);way(%s);relation(%s););out body qt;" % (bbox, bbox, bbox)
    path = out / (name + ".osm")
    part = path.with_name(path.name + ".part")
    size = 0
    for attempt in range(6):
        server = OVERPASS[attempt % len(OVERPASS)]
        request = urllib.request.Request(server, data=urllib.parse.urlencode({"data": query}).encode(),
                                         headers={"User-Agent": AGENT})
        print("map: asking %s for %s" % (urllib.parse.urlparse(server).netloc, bbox), flush=True)
        try:
            size = 0
            with urllib.request.urlopen(request, timeout=1200) as response, open(part, "wb") as f:
                while True:
                    chunk = response.read(1 << 20)
                    if not chunk:
                        break
                    f.write(chunk)
                    size += len(chunk)
            with open(part, "rb") as f:
                f.seek(max(0, size - 400))
                tail = f.read()
            if b"</osm>" in tail and b"runtime error" not in tail:
                break
            print("  the answer is not whole (%d bytes)" % size, flush=True)
        except (IOError, OSError) as e:
            print("  %s" % e, flush=True)
        size = 0
        time.sleep(10 + 10 * attempt)
    if size == 0:
        raise IOError("no Overpass server gave the map")
    part.replace(path)
    print("  %s: %.1f MB" % (path.name, size / 1e6), flush=True)
    return size


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("name")
    for edge in ("south", "west", "north", "east"):
        parser.add_argument(edge, type=float)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--cache", type=Path, default=Path(tempfile.gettempdir()) / "hill-data-cache")
    parser.add_argument("--only", default="heights,colour,map")
    args = parser.parse_args()
    box = (args.south, args.west, args.north, args.east)
    if not (-90 < args.south < args.north < 90 and -180 < args.west < args.east < 180):
        parser.error("the box is south west north east, in degrees")
    if (args.north - args.south) * (args.east - args.west) > 4.0:
        parser.error("the box is more than four square degrees: too much for this tool")
    args.out.mkdir(parents=True, exist_ok=True)
    args.cache.mkdir(parents=True, exist_ok=True)
    got = 0
    only = args.only.split(",")
    if "heights" in only:
        got += heights(args.name, box, args.out, args.cache)
    if "colour" in only:
        got += colour(args.name, box, args.out, args.cache)
    if "map" in only:
        got += osm(args.name, box, args.out)
    print("downloaded %.1f MB" % (got / 1e6))
    return 0


if __name__ == "__main__":
    sys.exit(main())
