using System.IO.Compression;
using System.Text;
using System.Text.Json;
using BitMiracle.LibTiff.Classic;
using OsmSharp;
using OsmSharp.Streams;

// A hill road baked from open map data into one file the app's hill road system reads
// (app/scripts/env/systems/hillroad.gd): the road's line every 5 m, the land round it at two grains, the land's
// colour, the land's cover from the map (woods, heath, meadow, rock, scrub, built ground), and the lakes. A trial for judging comfort on a steep, twisting road: Kirkstone Pass, from Ambleside
// up Kirkstone Road to the top, then the A592 down to Ullswater.
//
//   dotnet run --project tools/hill_route -c Release -- <data folder> <output file> [kirkstone | snake]
//
// The data folder holds (read only, none of it is in this repository):
//   great-britain-260322.osm.pbf        OpenStreetMap, Great Britain extract (ODbL 1.0)
//   eng-wal-30m-geo.tif                 30 m bare-earth elevation, geographic (GEDTM30, CC-BY 4.0)
//   eng-wal-30m-geo.surroundcolour      land-cover colour on the same grid (ESA WorldCover 2021, CC-BY 4.0)
//
// The file (little endian): "HILL", version 1, the length of a JSON header, the header, the raw payload's size,
// the payload packed with zlib (Godot's COMPRESSION_DEFLATE). The header names each section's offset in the payload.
// Frame: x east, z south, y up (metres above sea level), metres from the first point of the road.

if (args.Length < 2)
{
    Console.Error.WriteLine("usage: hill_route <data folder> <output file> [kirkstone | snake]");
    return 2;
}
string dataDir = args[0], outPath = args[1], routeName = args.Length > 2 ? args[2] : "kirkstone";

// The road goes the shortest way through a route's places (written from memory; each snaps to the nearest road, and
// the roads' names along the way are printed to check). Nodes are kept over a box wide enough for the whole of the
// lakes the land reaches.
(double Lat, double Lon)[] via;
double MinLat, MaxLat, MinLon, MaxLon;
switch (routeName)
{
    case "kirkstone":
        // Ambleside, the top of Kirkstone Pass, the head of Ullswater (Ullswater and Windermere whole).
        via = [(54.4338, -2.9612), (54.4645, -2.9258), (54.5442, -2.9493)];
        (MinLat, MaxLat, MinLon, MaxLon) = (54.24, 54.68, -3.10, -2.74);
        break;
    case "snake":
        // The A57 Snake Pass: Glossop, the summit, the Ashopton viaduct on Ladybower (the Derwent reservoirs whole).
        via = [(53.4437, -1.9488), (53.4330, -1.8694), (53.3745, -1.7045)];
        (MinLat, MaxLat, MinLon, MaxLon) = (53.27, 53.56, -2.08, -1.58);
        break;
    default:
        Console.Error.WriteLine("no such route: " + routeName);
        return 2;
}
const double Step = 5.0;          // the road's line
const double Fine = 10.0;         // the land near the road
const int TileCells = 30;         // a near tile: 30 x 30 fine cells, 5 x 5 far cells
const double Far = 60.0;          // the land beyond
const double Margin = 6000.0;     // land kept beyond the road's box
const double NearReach = 130.0;   // a tile is near when the road passes within this of it
const double ColourCell = 30.0;
string[] drivable = ["trunk", "primary", "secondary", "tertiary", "unclassified", "residential",
    "trunk_link", "primary_link", "secondary_link", "tertiary_link"];

var nodes = new Dictionary<long, (double Lat, double Lon)>();
var wayNodes = new Dictionary<long, long[]>();
var roads = new List<(long Id, string Name)>();
var waterWays = new List<long>();
var waterRels = new List<long[]>();
// Land cover from the map: what a way's or a relation's tags say grows or lies there.
var coverWays = new List<(long Id, byte Cover)>();
var coverRels = new List<(long[] Ways, byte Cover)>();
Console.WriteLine("reading the map...");
using (var fs = File.OpenRead(Path.Combine(dataDir, "great-britain-260322.osm.pbf")))
{
    foreach (var e in new PBFOsmStreamSource(fs))
    {
        if (e.Type == OsmGeoType.Node)
        {
            var nd = (Node)e;
            if (nd.Latitude is double la && nd.Longitude is double lo && la >= MinLat && la <= MaxLat && lo >= MinLon && lo <= MaxLon)
                nodes[nd.Id!.Value] = (la, lo);
        }
        else if (e.Type == OsmGeoType.Way)
        {
            var w = (Way)e;
            if (w.Nodes is null || w.Nodes.Length < 2 || !w.Nodes.All(nodes.ContainsKey)) continue;
            wayNodes[w.Id!.Value] = w.Nodes;
            string? hw = null, nat = null, name = null, rf = null;
            if (w.Tags is not null)
            {
                w.Tags.TryGetValue("highway", out hw);
                w.Tags.TryGetValue("natural", out nat);
                w.Tags.TryGetValue("name", out name);
                w.Tags.TryGetValue("ref", out rf);
            }
            if (hw is not null && drivable.Contains(hw)) roads.Add((w.Id.Value, ((rf ?? "") + " " + (name ?? "")).Trim()));
            if (nat == "water") waterWays.Add(w.Id.Value);
            byte cover = Cover.Of(w.Tags);
            if (cover != 0) coverWays.Add((w.Id.Value, cover));
        }
        else if (e.Type == OsmGeoType.Relation)
        {
            var r = (Relation)e;
            if (r.Tags is null || r.Members is null) continue;
            r.Tags.TryGetValue("natural", out string? nat);
            byte cover = Cover.Of(r.Tags);
            if (nat != "water" && cover == 0) continue;
            var outerAll = r.Members.Where(m => m.Type == OsmGeoType.Way && m.Role != "inner").Select(m => m.Id).ToArray();
            if (outerAll.Length == 0) continue;
            if (nat == "water" && outerAll.All(wayNodes.ContainsKey)) waterRels.Add(outerAll);
            // A wood's relation may run past the box: the ways that are here are still drawn.
            if (cover != 0) coverRels.Add((outerAll.Where(wayNodes.ContainsKey).ToArray(), cover));
        }
    }
}
Console.WriteLine(nodes.Count + " nodes, " + roads.Count + " roads, " + waterWays.Count + " + " + waterRels.Count + " waters");

// --- The road: the shortest way through the places ---------------------------------------------------------------------
var adj = new Dictionary<long, List<(long To, double M, int Road)>>();
void Link(long a, long b, double m, int road)
{
    if (!adj.TryGetValue(a, out var l)) adj[a] = l = [];
    l.Add((b, m, road));
}
for (int i = 0; i < roads.Count; i++)
{
    long[] ns = wayNodes[roads[i].Id];
    for (int k = 0; k + 1 < ns.Length; k++)
    {
        double m = Geo.Metres(nodes[ns[k]], nodes[ns[k + 1]]);
        Link(ns[k], ns[k + 1], m, i);
        Link(ns[k + 1], ns[k], m, i);
    }
}
long Nearest((double Lat, double Lon) p) => adj.Keys.MinBy(id => Geo.Metres(nodes[id], p));
var path = new List<long>();
var names = new List<string>();
for (int leg = 0; leg + 1 < via.Length; leg++)
{
    long from = Nearest(via[leg]), to = Nearest(via[leg + 1]);
    var dist = new Dictionary<long, double> { [from] = 0.0 };
    var prev = new Dictionary<long, (long Node, int Road)>();
    var pq = new PriorityQueue<long, double>();
    pq.Enqueue(from, 0.0);
    while (pq.TryDequeue(out long u, out double du))
    {
        if (u == to) break;
        if (du > dist[u]) continue;
        foreach (var (v, m, road) in adj[u])
        {
            double nd = du + m;
            if (!dist.TryGetValue(v, out double old) || nd < old)
            {
                dist[v] = nd;
                prev[v] = (u, road);
                pq.Enqueue(v, nd);
            }
        }
    }
    if (!prev.ContainsKey(to))
    {
        Console.Error.WriteLine("no road for leg " + leg);
        return 3;
    }
    var part = new List<long>();
    var partNames = new List<string>();
    for (long at = to; at != from; at = prev[at].Node)
    {
        part.Add(at);
        partNames.Add(roads[prev[at].Road].Name);
    }
    part.Add(from);
    part.Reverse();
    partNames.Reverse();
    if (path.Count > 0) part.RemoveAt(0);
    path.AddRange(part);
    foreach (string nm in partNames)
        if (names.Count == 0 || names[^1] != nm) names.Add(nm);
    Console.WriteLine("leg " + leg + ": " + (dist[to] / 1000.0).ToString("F2") + " km");
}
Console.WriteLine("along: " + string.Join(" > ", names));

var origin = nodes[path[0]];
double mLat = Geo.R * Math.PI / 180.0, mLon = mLat * Math.Cos(origin.Lat * Math.PI / 180.0);
(double X, double Z) Local((double Lat, double Lon) p) => ((p.Lon - origin.Lon) * mLon, -(p.Lat - origin.Lat) * mLat);
(double Lat, double Lon) World(double x, double z) => (origin.Lat - z / mLat, origin.Lon + x / mLon);

// The line every Step metres, its corners rounded a little, its level the land's smoothed along it.
var raw = path.Select(id => Local(nodes[id])).ToList();
var line = new List<(double X, double Z)>();
double carry = 0.0;
for (int i = 0; i + 1 < raw.Count; i++)
{
    double dx = raw[i + 1].X - raw[i].X, dz = raw[i + 1].Z - raw[i].Z, len = Math.Sqrt(dx * dx + dz * dz);
    if (len < 1e-6) continue;
    double t = carry;
    for (; t < len; t += Step) line.Add((raw[i].X + dx * t / len, raw[i].Z + dz * t / len));
    carry = t - len;
}
line = Smooth.Points(line, 1.6);
using var dem = new Dem(Path.Combine(dataDir, "eng-wal-30m-geo.tif"));
double Land(double x, double z)
{
    var w = World(x, z);
    return dem.Sample(w.Lat, w.Lon);
}
double[] level = Smooth.Values(line.Select(p => Land(p.X, p.Z)).ToArray(), 7.0);
int n = line.Count;
double steepest = 0.0;
for (int i = 0; i + 4 < n; i++) steepest = Math.Max(steepest, Math.Abs(level[i + 4] - level[i]) / (4 * Step));
Console.WriteLine("road: " + (n * Step / 1000.0).ToString("F2") + " km, " + level.Min().ToString("F0") + " to "
    + level.Max().ToString("F0") + " m, steepest " + (steepest * 100.0).ToString("F0") + " %");

// --- The land ----------------------------------------------------------------------------------------------------------
double tile = Fine * TileCells;
int per = (int)(Far / Fine);
int perTile = TileCells / per;
double x0 = Math.Floor((line.Min(p => p.X) - Margin) / tile) * tile, z0 = Math.Floor((line.Min(p => p.Z) - Margin) / tile) * tile;
int tilesX = (int)Math.Ceiling((line.Max(p => p.X) + Margin - x0) / tile), tilesZ = (int)Math.Ceiling((line.Max(p => p.Z) + Margin - z0) / tile);
int farW = tilesX * perTile, farH = tilesZ * perTile;
// The road's points in 50 m cells, for the nearest one.
var hash = new Dictionary<(int, int), List<int>>();
for (int i = 0; i < n; i++)
{
    var key = ((int)Math.Floor(line[i].X / 50.0), (int)Math.Floor(line[i].Z / 50.0));
    if (!hash.TryGetValue(key, out var l)) hash[key] = l = [];
    l.Add(i);
}
(double D, int I) NearRoad(double x, double z)
{
    int cx = (int)Math.Floor(x / 50.0), cz = (int)Math.Floor(z / 50.0);
    double best = 1e18;
    int bi = -1;
    for (int a = cx - 1; a <= cx + 1; a++)
        for (int b = cz - 1; b <= cz + 1; b++)
            if (hash.TryGetValue((a, b), out var l))
                foreach (int i in l)
                {
                    double d = (line[i].X - x) * (line[i].X - x) + (line[i].Z - z) * (line[i].Z - z);
                    if (d < best)
                    {
                        best = d;
                        bi = i;
                    }
                }
    return (Math.Sqrt(best), bi);
}
// The land's height: the elevation model's, and under and beside the road a bench cut a little below the road's
// level, so the road's own strip (hillroad.gd) is all that shows there.
const double BenchFull = 9.0, BenchEnd = 24.0, BenchDrop = 1.2;
double Height(double x, double z)
{
    double h = Land(x, z);
    var (d, i) = NearRoad(x, z);
    if (i < 0 || d >= BenchEnd) return h;
    double t = Math.Clamp((BenchEnd - d) / (BenchEnd - BenchFull), 0.0, 1.0);
    t = t * t * (3.0 - 2.0 * t);
    return h + (level[i] - BenchDrop - h) * t;
}
var farGrid = new ushort[(farW + 1) * (farH + 1)];
for (int j = 0; j <= farH; j++)
    for (int i = 0; i <= farW; i++)
        farGrid[j * (farW + 1) + i] = Pack(Height(x0 + i * Far, z0 + j * Far));
double FarAt(int i, int j) => farGrid[j * (farW + 1) + i] / 10.0;
// Near tiles: those the road passes within NearReach of.
var near = new HashSet<(int, int)>();
for (int i = 0; i < n; i++)
    for (int a = -1; a <= 1; a++)
        for (int b = -1; b <= 1; b++)
        {
            int tx = (int)Math.Floor((line[i].X + a * NearReach - x0) / tile), tz = (int)Math.Floor((line[i].Z + b * NearReach - z0) / tile);
            if (tx >= 0 && tz >= 0 && tx < tilesX && tz < tilesZ) near.Add((tx, tz));
        }
var nearList = near.OrderBy(t => t.Item2).ThenBy(t => t.Item1).ToList();
int side = TileCells + 1;
var nearData = new ushort[nearList.Count * side * side];
for (int t = 0; t < nearList.Count; t++)
{
    var (tx, tz) = nearList[t];
    for (int j = 0; j < side; j++)
        for (int i = 0; i < side; i++)
        {
            double h = Height(x0 + tx * tile + i * Fine, z0 + tz * tile + j * Fine);
            // An edge shared with the far land follows the far land's straight edges, so no gap opens.
            bool edgeX = (i == 0 && !near.Contains((tx - 1, tz))) || (i == TileCells && !near.Contains((tx + 1, tz)));
            bool edgeZ = (j == 0 && !near.Contains((tx, tz - 1))) || (j == TileCells && !near.Contains((tx, tz + 1)));
            if (edgeX)
            {
                int fi = tx * perTile + i / per, fj = tz * perTile + Math.Min(j / per, perTile - 1);
                double f = (j - (fj - tz * perTile) * per) / (double)per;
                h = FarAt(fi, fj) * (1.0 - f) + FarAt(fi, fj + 1) * f;
            }
            else if (edgeZ)
            {
                int fj = tz * perTile + j / per, fi = tx * perTile + Math.Min(i / per, perTile - 1);
                double f = (i - (fi - tx * perTile) * per) / (double)per;
                h = FarAt(fi, fj) * (1.0 - f) + FarAt(fi + 1, fj) * f;
            }
            nearData[(t * side + j) * side + i] = Pack(h);
        }
}
// The land beside the road 16 m either side (the outer edge of the road's own strip): left, then right of travel.
var edge = new float[n * 2];
for (int i = 0; i < n; i++)
{
    int a = Math.Max(i - 1, 0), b = Math.Min(i + 1, n - 1);
    double tx = line[b].X - line[a].X, tz = line[b].Z - line[a].Z, tl = Math.Max(Math.Sqrt(tx * tx + tz * tz), 1e-6);
    double rx = -tz / tl, rz = tx / tl;
    edge[i * 2] = (float)Land(line[i].X - rx * 16.0, line[i].Z - rz * 16.0);
    edge[i * 2 + 1] = (float)Land(line[i].X + rx * 16.0, line[i].Z + rz * 16.0);
}
// Colour.
int colW = (int)(farW * Far / ColourCell), colH = (int)(farH * Far / ColourCell);
var colour = new byte[colW * colH * 3];
using (var col = new SurroundColour(Path.Combine(dataDir, "eng-wal-30m-geo.surroundcolour")))
    for (int j = 0; j < colH; j++)
        for (int i = 0; i < colW; i++)
        {
            var w = World(x0 + (i + 0.5) * ColourCell, z0 + (j + 0.5) * ColourCell);
            int o = (j * colW + i) * 3;
            col.Sample(w.Lat, w.Lon, out colour[o], out colour[o + 1], out colour[o + 2]);
        }

// --- Land cover: one byte a colour cell (Cover's classes; 0 where the map says nothing) --------------------------------------
var coverGrid = new byte[colW * colH];
var coverRings = new List<(List<(double X, double Z)> Ring, byte Cover)>();
foreach (var (id, cover) in coverWays)
    if (wayNodes[id][0] == wayNodes[id][^1]) coverRings.Add((wayNodes[id].Select(nid => Local(nodes[nid])).ToList(), cover));
foreach (var (ways, cover) in coverRels)
    foreach (var ring in Geo.Join(ways.Select(id => wayNodes[id]).ToList()))
        coverRings.Add((ring.Select(nid => Local(nodes[nid])).ToList(), cover));
// Painted in the classes' order, so a wood drawn inside a fell shows.
foreach (var (ring, cover) in coverRings.OrderBy(r => r.Cover))
{
    double minZ = ring.Min(q => q.Z), maxZ = ring.Max(q => q.Z);
    int j0 = Math.Max(0, (int)Math.Floor((minZ - z0) / ColourCell)), j1 = Math.Min(colH - 1, (int)Math.Ceiling((maxZ - z0) / ColourCell));
    var cuts = new List<double>();
    for (int j = j0; j <= j1; j++)
    {
        double z = z0 + (j + 0.5) * ColourCell;
        cuts.Clear();
        for (int k = 0; k + 1 < ring.Count; k++)
        {
            var a = ring[k];
            var b = ring[k + 1];
            if ((a.Z <= z) != (b.Z <= z)) cuts.Add(a.X + (b.X - a.X) * (z - a.Z) / (b.Z - a.Z));
        }
        cuts.Sort();
        for (int k = 0; k + 1 < cuts.Count; k += 2)
        {
            int i0 = Math.Max(0, (int)Math.Ceiling((cuts[k] - x0) / ColourCell - 0.5)), i1 = Math.Min(colW - 1, (int)Math.Floor((cuts[k + 1] - x0) / ColourCell - 0.5));
            for (int i = i0; i <= i1; i++) coverGrid[j * colW + i] = cover;
        }
    }
}
var coverCount = new int[8];
foreach (byte c in coverGrid) coverCount[c]++;
Console.WriteLine("cover (none, meadow, heath, rock, scrub, built, wood): " + string.Join(", ", coverCount.Take(7).Select(c => (100.0 * c / coverGrid.Length).ToString("F1") + " %")));

// --- Lakes -------------------------------------------------------------------------------------------------------------
var rings = new List<List<long>>();
foreach (long id in waterWays)
    if (wayNodes[id][0] == wayNodes[id][^1]) rings.Add(wayNodes[id].ToList());
foreach (long[] rel in waterRels) rings.AddRange(Geo.Join(rel.Select(id => wayNodes[id]).ToList()));
var lakes = new List<(float Level, List<(double X, double Z)> Ring)>();
foreach (var ring in rings)
{
    var pts = ring.Select(id => Local(nodes[id])).ToList();
    pts.RemoveAt(pts.Count - 1);
    double area = 0.0;
    for (int i = 0; i < pts.Count; i++)
    {
        var p = pts[i];
        var q = pts[(i + 1) % pts.Count];
        area += p.X * q.Z - q.X * p.Z;
    }
    if (Math.Abs(area) * 0.5 < 15000.0) continue;
    if (pts.All(p => p.X < x0 || p.Z < z0 || p.X > x0 + farW * Far || p.Z > z0 + farH * Far)) continue;
    // The water's level: the middle value of the land along its shore (the model is flat across a lake, and a
    // shore point is as often a little inside the flat as outside it).
    var shore = pts.Select(p => Land(p.X, p.Z)).OrderBy(v => v).ToList();
    double lvl = shore[shore.Count / 2];
    lakes.Add(((float)lvl, pts));
    Console.WriteLine("water: " + (Math.Abs(area) * 0.5 / 1e6).ToString("F2") + " km2 at " + lvl.ToString("F0") + " m, " + pts.Count + " points");
}

// --- The file ----------------------------------------------------------------------------------------------------------
using var payload = new MemoryStream();
using var bw = new BinaryWriter(payload);
var offsets = new Dictionary<string, long>();
offsets["line"] = payload.Position;
for (int i = 0; i < n; i++)
{
    bw.Write((float)line[i].X);
    bw.Write((float)line[i].Z);
    bw.Write((float)level[i]);
}
bw.Flush();
offsets["edge"] = payload.Position;
foreach (float f in edge) bw.Write(f);
bw.Flush();
offsets["far"] = payload.Position;
foreach (ushort h in farGrid) bw.Write(h);
bw.Flush();
offsets["near_index"] = payload.Position;
foreach (var (tx, tz) in nearList)
{
    bw.Write((ushort)tx);
    bw.Write((ushort)tz);
}
bw.Flush();
offsets["near"] = payload.Position;
foreach (ushort h in nearData) bw.Write(h);
bw.Flush();
offsets["colour"] = payload.Position;
bw.Write(colour);
bw.Flush();
offsets["cover"] = payload.Position;
bw.Write(coverGrid);
bw.Flush();
offsets["lakes"] = payload.Position;
foreach (var (lvl, ring) in lakes)
{
    bw.Write(lvl);
    bw.Write(ring.Count);
    foreach (var p in ring)
    {
        bw.Write((float)p.X);
        bw.Write((float)p.Z);
    }
}
bw.Flush();
var header = new Dictionary<string, object>
{
    ["origin_lat"] = Math.Round(origin.Lat, 6), ["origin_lon"] = Math.Round(origin.Lon, 6),
    ["points"] = n, ["step"] = Step, ["x0"] = x0, ["z0"] = z0,
    ["far_w"] = farW, ["far_h"] = farH, ["far_cell"] = Far,
    ["tiles"] = nearList.Count, ["tile_cells"] = TileCells, ["fine_cell"] = Fine,
    ["colour_w"] = colW, ["colour_h"] = colH, ["colour_cell"] = ColourCell,
    ["lakes"] = lakes.Count, ["height_unit"] = 0.1, ["offsets"] = offsets,
    ["sources"] = "OpenStreetMap contributors (ODbL 1.0); GEDTM30 v1.2 (CC-BY 4.0); ESA WorldCover 2021 (CC-BY 4.0)",
};
byte[] json = Encoding.UTF8.GetBytes(JsonSerializer.Serialize(header));
byte[] rawBytes = payload.ToArray();
using (var o = File.Create(outPath))
{
    using (var w = new BinaryWriter(o, Encoding.UTF8, leaveOpen: true))
    {
        w.Write("HILL"u8);
        w.Write(1);
        w.Write(json.Length);
        w.Write(json);
        w.Write(rawBytes.Length);
    }
    using var z = new ZLibStream(o, CompressionLevel.SmallestSize, leaveOpen: true);
    z.Write(rawBytes);
}
Console.WriteLine(outPath + ": " + (new FileInfo(outPath).Length / 1e6).ToString("F2") + " MB (" + (rawBytes.Length / 1e6).ToString("F1")
    + " raw); land " + (farW * Far / 1000.0).ToString("F1") + " x " + (farH * Far / 1000.0).ToString("F1") + " km, "
    + nearList.Count + " near tiles, " + lakes.Count + " waters");
return 0;

static ushort Pack(double h) => (ushort)Math.Clamp(Math.Round((double.IsFinite(h) ? h : 0.0) * 10.0), 0.0, 65535.0);

/// <summary>Land cover classes, in the order they are painted (a later one over an earlier).</summary>
static class Cover
{
    public const byte Meadow = 1, Heath = 2, Rock = 3, Scrub = 4, Built = 5, Wood = 6;

    public static byte Of(OsmSharp.Tags.TagsCollectionBase? tags)
    {
        if (tags is null) return 0;
        tags.TryGetValue("natural", out string? nat);
        tags.TryGetValue("landuse", out string? use);
        if (nat == "wood" || use == "forest") return Wood;
        if (use is "residential" or "farmyard" or "commercial" or "retail") return Built;
        if (nat == "scrub") return Scrub;
        if (nat is "bare_rock" or "scree") return Rock;
        if (nat is "heath" or "fell" or "moor") return Heath;
        if (use is "meadow" or "farmland" or "grass" || nat == "grassland") return Meadow;
        return 0;
    }
}

static class Geo
{
    public const double R = 6371008.8;

    public static double Metres((double Lat, double Lon) a, (double Lat, double Lon) b)
    {
        double la = (a.Lat + b.Lat) * 0.5 * Math.PI / 180.0;
        double dx = (b.Lon - a.Lon) * Math.PI / 180.0 * Math.Cos(la) * R, dy = (b.Lat - a.Lat) * Math.PI / 180.0 * R;
        return Math.Sqrt(dx * dx + dy * dy);
    }

    /// <summary>Ways joined end to end into closed rings.</summary>
    public static List<List<long>> Join(List<long[]> ways)
    {
        var rings = new List<List<long>>();
        var left = ways.Select(w => w.ToList()).ToList();
        while (left.Count > 0)
        {
            var ring = left[0];
            left.RemoveAt(0);
            bool grew = true;
            while (ring[0] != ring[^1] && grew)
            {
                grew = false;
                for (int i = 0; i < left.Count; i++)
                {
                    var w = left[i];
                    if (w[0] == ring[^1]) ring.AddRange(w.Skip(1));
                    else if (w[^1] == ring[^1]) ring.AddRange(Enumerable.Reverse(w).Skip(1));
                    else continue;
                    left.RemoveAt(i);
                    grew = true;
                    break;
                }
            }
            if (ring[0] == ring[^1] && ring.Count > 3) rings.Add(ring);
        }
        return rings;
    }
}

static class Smooth
{
    public static double[] Values(double[] v, double sigma)
    {
        int r = (int)Math.Ceiling(sigma * 3.0);
        var o = new double[v.Length];
        for (int i = 0; i < v.Length; i++)
        {
            double s = 0.0, wsum = 0.0;
            for (int k = -r; k <= r; k++)
            {
                int j = Math.Clamp(i + k, 0, v.Length - 1);
                double w = Math.Exp(-0.5 * k * k / (sigma * sigma));
                s += v[j] * w;
                wsum += w;
            }
            o[i] = s / wsum;
        }
        return o;
    }

    public static List<(double X, double Z)> Points(List<(double X, double Z)> p, double sigma)
    {
        double[] x = Values(p.Select(q => q.X).ToArray(), sigma), z = Values(p.Select(q => q.Z).ToArray(), sigma);
        return x.Select((v, i) => (v, z[i])).ToList();
    }
}

/// <summary>The 30 m elevation model (a tiled float GeoTIFF in degrees), read smoothly (Catmull-Rom).</summary>
sealed class Dem : IDisposable
{
    readonly Tiff _tiff;
    readonly int _w, _h, _tw, _th;
    readonly double _lon0, _lat0, _pLon, _pLat;
    readonly Dictionary<(int, int), float[]> _cache = new();
    readonly byte[] _buf;

    public Dem(string path)
    {
        Tiff.SetErrorHandler(new Quiet());
        _tiff = Tiff.Open(path, "r") ?? throw new InvalidOperationException("cannot open " + path);
        _w = _tiff.GetField(TiffTag.IMAGEWIDTH)[0].ToInt();
        _h = _tiff.GetField(TiffTag.IMAGELENGTH)[0].ToInt();
        _tw = _tiff.GetField(TiffTag.TILEWIDTH)[0].ToInt();
        _th = _tiff.GetField(TiffTag.TILELENGTH)[0].ToInt();
        double[] scale = _tiff.GetField((TiffTag)33550)[1].ToDoubleArray(), tie = _tiff.GetField((TiffTag)33922)[1].ToDoubleArray();
        _pLon = scale[0];
        _pLat = scale[1];
        _lon0 = tie[3];
        _lat0 = tie[4];
        _buf = new byte[_tw * _th * 4];
    }

    public double Sample(double lat, double lon)
    {
        double fx = (lon - _lon0) / _pLon - 0.5, fy = (_lat0 - lat) / _pLat - 0.5;
        int x = (int)Math.Floor(fx), y = (int)Math.Floor(fy);
        double tx = fx - x, ty = fy - y;
        Span<double> rows = stackalloc double[4];
        for (int j = 0; j < 4; j++)
            rows[j] = Cubic(Pixel(x - 1, y - 1 + j), Pixel(x, y - 1 + j), Pixel(x + 1, y - 1 + j), Pixel(x + 2, y - 1 + j), tx);
        return Cubic(rows[0], rows[1], rows[2], rows[3], ty);
    }

    static double Cubic(double a, double b, double c, double d, double t) =>
        b + 0.5 * t * (c - a + t * (2.0 * a - 5.0 * b + 4.0 * c - d + t * (3.0 * (b - c) + d - a)));

    double Pixel(int x, int y)
    {
        x = Math.Clamp(x, 0, _w - 1);
        y = Math.Clamp(y, 0, _h - 1);
        int tx = x / _tw, ty = y / _th;
        if (!_cache.TryGetValue((tx, ty), out var tile))
        {
            _tiff.ReadTile(_buf, 0, tx * _tw, ty * _th, 0, 0);
            tile = new float[_tw * _th];
            Buffer.BlockCopy(_buf, 0, tile, 0, _buf.Length);
            _cache[(tx, ty)] = tile;
        }
        float v = tile[(y % _th) * _tw + (x % _tw)];
        return float.IsFinite(v) && v > -1000f ? v : 0.0;
    }

    public void Dispose() => _tiff.Dispose();

    sealed class Quiet : TiffErrorHandler
    {
        public override void WarningHandler(Tiff tif, string method, string format, params object[] args) { }
        public override void WarningHandlerExt(Tiff tif, object clientData, string method, string format, params object[] args) { }
    }
}

/// <summary>The land-cover colour beside the elevation model (a packed form: 4 x 4 blocks of two 5:6:5 colours
/// and sixteen 2-bit choices).</summary>
sealed class SurroundColour : IDisposable
{
    readonly FileStream _fs;
    readonly int _w, _h;
    readonly double _lon0, _lat0, _pLon, _pLat;
    readonly byte[] _block = new byte[8];

    public SurroundColour(string path)
    {
        _fs = File.OpenRead(path);
        using var br = new BinaryReader(_fs, Encoding.UTF8, leaveOpen: true);
        if (!br.ReadBytes(8).AsSpan().SequenceEqual("ATLASCLR"u8)) throw new InvalidDataException("not a colour file");
        br.ReadInt32();
        _w = br.ReadInt32();
        _h = br.ReadInt32();
        br.ReadInt32();
        _lon0 = br.ReadDouble();
        _lat0 = br.ReadDouble();
        _pLon = br.ReadDouble();
        _pLat = br.ReadDouble();
    }

    public void Sample(double lat, double lon, out byte r, out byte g, out byte b)
    {
        int x = Math.Clamp((int)((lon - _lon0) / _pLon), 0, _w - 1), y = Math.Clamp((int)((_lat0 - lat) / _pLat), 0, _h - 1);
        _fs.Seek(64L + ((long)(y / 4) * (_w / 4) + x / 4) * 8L, SeekOrigin.Begin);
        _fs.ReadExactly(_block);
        ushort c0 = BitConverter.ToUInt16(_block, 0), c1 = BitConverter.ToUInt16(_block, 2);
        Span<byte> pal = stackalloc byte[12];
        Expand(c0, pal);
        Expand(c1, pal[3..]);
        for (int c = 0; c < 3; c++)
        {
            int a = pal[c], b2 = pal[3 + c];
            pal[6 + c] = (byte)(c0 > c1 ? (2 * a + b2) / 3 : (a + b2) / 2);
            pal[9 + c] = (byte)(c0 > c1 ? (a + 2 * b2) / 3 : 0);
        }
        int idx = (int)((BitConverter.ToUInt32(_block, 4) >> (2 * (4 * (y % 4) + x % 4))) & 3u);
        r = pal[idx * 3];
        g = pal[idx * 3 + 1];
        b = pal[idx * 3 + 2];
    }

    static void Expand(ushort v, Span<byte> rgb)
    {
        int r = (v >> 11) & 31, g = (v >> 5) & 63, b = v & 31;
        rgb[0] = (byte)((r << 3) | (r >> 2));
        rgb[1] = (byte)((g << 2) | (g >> 4));
        rgb[2] = (byte)((b << 3) | (b >> 2));
    }

    public void Dispose() => _fs.Dispose();
}
