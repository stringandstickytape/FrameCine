using System.IO.Compression;
using System.Text;
using System.Text.Json;
using BitMiracle.LibTiff.Classic;
using OsmSharp;
using OsmSharp.Streams;

// A hill road baked from open map data into one file the app's hill road system reads
// (app/scripts/env/systems/hillroad.gd): the road's line every 5 m, the land round it at two grains, the land's
// colour, the land's cover from the map (woods, heath, meadow, rock, scrub, built ground), the lakes, the places
// along the way (the header's "places") and the buildings beside the road. Where the line crosses water the road
// is lifted onto a causeway.
//
//   dotnet run --project tools/hill_route -c Release -- <data folder> <output file> <route> [dry]
//
// Routes: see the switch below. "dry" stops once the road is found and printed (to check a new route's places).
//
// The data folder holds (read only, none of it is in this repository):
//   great-britain-260322.osm.pbf        OpenStreetMap, Great Britain extract (ODbL 1.0)
//   eng-wal-30m-geo.tif                 30 m bare-earth elevation, geographic (GEDTM30, CC-BY 4.0)
//   eng-wal-30m-geo.surroundcolour      land-cover colour on the same grid (ESA WorldCover 2021, CC-BY 4.0)
// A route outside England and Wales names its own files (mapFile, dataSet below): the heights and the colour of a
// box, made by tools/hill_data/fetch.py (<name>-30m-geo.tif, <name>-30m-geo.surroundcolour), and the map as one or
// more regional extracts (download.geofabrik.de; a line over a border needs both countries') or the fetch's <name>.osm.
//
// The file (little endian): "HILL", version 1, the length of a JSON header, the header, the raw payload's size,
// the payload packed with zlib (Godot's COMPRESSION_DEFLATE). The header names each section's offset in the payload.
// Frame: x east, z south, y up (metres above sea level), metres from the first point of the road.

if (args.Length < 2)
{
    Console.Error.WriteLine("usage: hill_route <data folder> <output file> <route> [dry]");
    return 2;
}
string dataDir = args[0], outPath = args[1], routeName = args.Length > 2 ? args[2] : "kirkstone";
bool dry = args.Length > 3 && args[3] == "dry";

// The road goes the shortest way through a route's places (written from memory; each snaps to the nearest road, and
// the roads' names along the way are printed to check). Nodes are kept over a box wide enough for the whole of the
// lakes the land reaches.
(double Lat, double Lon)[] via;
// A place snaps to this road where it has a point within 400 m (its number, as the map's "ref" has it), else to
// the nearest road of any kind.
string snapRef = "";
// A route round a lake: its places are taken from the shore of the largest water in the box, this many of them.
int roundWater = 0;
// A railway: the line is the map's rails, with its tunnels, bridges and stations (the header's "rail").
bool rail = false;
// The map's kind of railway that the line is ("rail"; "narrow_gauge" for a metre-gauge mountain line).
string railKind = "rail";
// The map (.osm.pbf files, or .osm for XML; more than one with ";" between, read in turn, a thing in two of them
// taken once) and the name of the heights and the colour (<dataSet>.tif, .surroundcolour).
string mapFile = "great-britain-260322.osm.pbf", dataSet = "eng-wal-30m-geo";
// A terminus's station is kept when its place on the map is at least this far from the buffers, metres.
double terminusKeep = 45.0;
// A railway by way of places may begin and end on any track within this of its first and last place, metres (0: on
// the track nearest each). A terminus's yard: the nearest track may be a siding with no way out but by backing.
double endReach = 0.0;
// A railway's stations the map has near the line that are not the line's own (a narrow-gauge railway's, a metro's),
// and the names to write for the map's (a name in two languages).
string[] skipStations = [];
var stationNames = new Dictionary<string, string>();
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
    case "fosse":
        // The Fosse Way (A429), the Roman road over the Cotswolds: Stow-on-the-Wold, Northleach, Cirencester.
        via = [(51.9265, -1.7245), (51.7350, -1.9480)];
        snapRef = "A429";
        (MinLat, MaxLat, MinLon, MaxLon) = (51.65, 52.01, -2.07, -1.60);
        break;
    case "exmoor":
        // The A39 along the Exmoor coast: Porlock, County Gate, Countisbury, Lynmouth.
        via = [(51.2085, -3.5960), (51.2255, -3.7300), (51.2300, -3.8290)];
        snapRef = "A39";
        (MinLat, MaxLat, MinLon, MaxLon) = (51.12, 51.32, -3.95, -3.47);
        break;
    case "moors":
        // The A169 over the North York Moors: Pickering, Saltergate and the Hole of Horcum, Sleights.
        via = [(54.2560, -0.7730), (54.3330, -0.6905), (54.4480, -0.6660)];
        snapRef = "A169";
        (MinLat, MaxLat, MinLon, MaxLon) = (54.21, 54.54, -0.85, -0.53);
        break;
    case "llanberis":
        // The A4086: Capel Curig, Pen-y-Gwryd, Pen-y-Pass, down the Pass of Llanberis to the lakes.
        via = [(53.1040, -3.9150), (53.0820, -4.0020), (53.0805, -4.0210), (53.1190, -4.1250)];
        snapRef = "A4086";
        (MinLat, MaxLat, MinLon, MaxLon) = (53.01, 53.20, -4.25, -3.79);
        break;
    case "newforest":
        // The New Forest's ornamental drives: Bolderwood, across the A35, Rhinefield, Brockenhurst.
        via = [(50.8905, -1.6780), (50.8475, -1.6270), (50.8255, -1.6190), (50.8195, -1.5790)];
        (MinLat, MaxLat, MinLon, MaxLon) = (50.74, 50.97, -1.80, -1.45);
        break;
    case "hartside":
        // The A686 over Hartside in the North Pennines: Melmerby, the summit, Alston.
        via = [(54.7290, -2.5990), (54.7705, -2.5500), (54.8115, -2.4400)];
        snapRef = "A686";
        (MinLat, MaxLat, MinLon, MaxLon) = (54.66, 54.88, -2.72, -2.33);
        break;
    case "norfolk":
        // The A149 along the North Norfolk coast: Brancaster, Burnham Overy, Wells, Stiffkey, Blakeney, Cley.
        via = [(52.9625, 0.6385), (52.9530, 0.8490), (52.9535, 1.0440)];
        snapRef = "A149";
        (MinLat, MaxLat, MinLon, MaxLon) = (52.86, 53.03, 0.54, 1.14);
        break;
    case "wye":
        // The A466 up the Wye Valley: St Arvans, Tintern, Llandogo, Redbrook, Monmouth.
        via = [(51.6665, -2.6950), (51.6970, -2.6800), (51.7330, -2.6880), (51.8050, -2.7100)];
        snapRef = "A466";
        (MinLat, MaxLat, MinLon, MaxLon) = (51.60, 51.87, -2.84, -2.55);
        break;
    case "settle":
        // The Settle and Carlisle line: Settle, Horton-in-Ribblesdale, Ribblehead and its viaduct, Blea Moor tunnel,
        // Dent, Rise Hill tunnel, Garsdale. Its two ends only: a place between them could snap to the other track,
        // and the way to it is by the next crossover and back.
        via = [(54.0668, -2.2807), (54.3214, -2.3263)];
        rail = true;
        (MinLat, MaxLat, MinLon, MaxLon) = (53.99, 54.40, -2.55, -2.10);
        break;
    case "hope":
        // Sheffield to Manchester Oxford Road by the Hope Valley: Totley tunnel, Grindleford, Edale, Cowburn tunnel,
        // Chinley, the chord to Hazel Grove, Stockport and its viaduct, Manchester Piccadilly's through platforms.
        via = [(53.3783, -1.4622), (53.3056, -1.6262), (53.3650, -1.8166), (53.4055, -2.1630), (53.4766, -2.2296),
            (53.4740, -2.2420)];
        rail = true;
        (MinLat, MaxLat, MinLon, MaxLon) = (53.25, 53.53, -2.31, -1.40);
        break;
    case "dawlish":
        // Exeter St Davids to Newton Abbot by the sea wall: the Exe's estuary, Starcross, Dawlish Warren, Dawlish,
        // the five tunnels through the red cliffs, Teignmouth, the Teign's estuary. Its two ends only (as "settle").
        via = [(50.7292, -3.5435), (50.5300, -3.5990)];
        rail = true;
        (MinLat, MaxLat, MinLon, MaxLon) = (50.47, 50.78, -3.68, -3.36);
        break;
    case "cambrian":
        // The Cambrian Coast line: Machynlleth, the Dovey's estuary, Aberdovey, Tywyn, the cliffs at Friog, Barmouth
        // Bridge over the Mawddach, Harlech under its castle, Porthmadog, Criccieth, Pwllheli.
        via = [(52.5952, -3.8546), (52.8878, -4.4167)];
        rail = true;
        skipStations = ["Tywyn Wharf", "Fairbourne (FR)", "Porthmadog (WHHR)", "Gelert's Farm"];
        (MinLat, MaxLat, MinLon, MaxLon) = (52.50, 52.98, -4.52, -3.78);
        break;
    case "conwy":
        // The Conwy Valley line: Llandudno, Deganwy, Llandudno Junction, up the Conwy's estuary and valley to
        // Betws-y-Coed, the Lledr valley, the long tunnel to Blaenau Ffestiniog.
        via = [(53.3210, -3.8270), (53.2840, -3.8090), (52.9945, -3.9385)];
        rail = true;
        stationNames["Gogledd Llanrwst / North Llanrwst"] = "North Llanrwst";
        (MinLat, MaxLat, MinLon, MaxLon) = (52.94, 53.37, -4.06, -3.68);
        break;
    case "berwick":
        // The East Coast main line, Durham to Berwick-upon-Tweed: Durham's viaduct, the Tyne at Newcastle, Morpeth's
        // curve, Alnmouth, the coast by Lindisfarne, the Royal Border Bridge over the Tweed.
        via = [(54.7794, -1.5817), (55.7743, -2.0107)];
        rail = true;
        skipStations = ["Central Station", "Chillingham Road"];
        (MinLat, MaxLat, MinLon, MaxLon) = (54.72, 55.83, -2.14, -1.36);
        break;
    case "heartwales":
        // The Heart of Wales line, Llandovery to Llandrindod: Cynghordy viaduct, Sugar Loaf tunnel and summit,
        // Llanwrtyd, Garth, Builth Road. The line of a night train that never was (its profile).
        via = [(51.9953, -3.8030), (52.2423, -3.3790)];
        rail = true;
        (MinLat, MaxLat, MinLon, MaxLon) = (51.93, 52.31, -3.92, -3.26);
        break;
    case "bernina":
        // The Bernina line, St. Moritz to Tirano: Pontresina, the Morteratsch glacier's valley, the lakes of the pass
        // and Ospizio Bernina (2253 m), Alp Gruem, the loops down to Poschiavo, its lake, the spiral viaduct at
        // Brusio, the border, Tirano (429 m). Metre gauge. By Ospizio Bernina and Poschiavo (points of the line itself), so
        // the search is the one that does not double back over the points of a station's yard.
        via = [(46.4983, 9.8463), (46.40878, 10.01970), (46.32408, 10.05440), (46.2160, 10.1665)];
        rail = true;
        railKind = "narrow_gauge";
        terminusKeep = 0.0;
        endReach = 80.0;
        stationNames["Tirano RhB"] = "Tirano";
        skipStations = ["Tirano RFI"];
        mapFile = "switzerland-latest.osm.pbf;italy-nord-ovest-latest.osm.pbf";
        dataSet = "bernina-30m-geo";
        (MinLat, MaxLat, MinLon, MaxLon) = (46.14, 46.58, 9.74, 10.28);
        break;
    case "vyrnwy":
        // Round Lake Vyrnwy by its shore road (B4393): the dam, the north shore, the head of the lake, the south
        // shore, the dam again.
        via = [];
        roundWater = 8;
        (MinLat, MaxLat, MinLon, MaxLon) = (52.68, 52.88, -3.70, -3.34);
        break;
    default:
        Console.Error.WriteLine("no such route: " + routeName);
        return 2;
}
const double Step = 5.0;          // the road's line
double RailEven = double.Parse(Environment.GetEnvironmentVariable("RAIL_EVEN") ?? "140");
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
var buildingWays = new List<long>();
// A building's height (m; 0: the map does not say) and kind (0 not said, 1 a house, 2 a terrace, 3 flats, 4 works or
// a warehouse, 5 shops or offices, 6 a church, a school, a station or the like).
var buildingInfo = new Dictionary<long, (float High, float Kind)>();
// A railway's ways with overhead wires.
var roadWired = new List<bool>();
var placeNodes = new List<(double Lat, double Lon, string Name, string Kind)>();
// A railway's: each rail way's kind (0 open, 1 tunnel, 2 bridge) and cost, the stations, the platforms, the roads on
// bridges (those over the line), the level crossings.
var roadKind = new List<byte>();
var roadCost = new List<double>();
var stationNodes = new List<(double Lat, double Lon, string Name)>();
var platformWays = new List<long>();
var bridgeRoads = new List<long>();
var crossingNodes = new List<(double Lat, double Lon)>();
Console.WriteLine("reading the map...");
var seenRelations = new HashSet<long>();
foreach (string oneMap in mapFile.Split(';'))
using (var fs = File.OpenRead(Path.Combine(dataDir, oneMap)))
{
    IEnumerable<OsmGeo> map = oneMap.EndsWith(".pbf") ? new PBFOsmStreamSource(fs) : new XmlOsmStreamSource(fs);
    foreach (var e in map)
    {
        if (e.Type == OsmGeoType.Node)
        {
            var nd = (Node)e;
            if (nd.Latitude is double la && nd.Longitude is double lo && la >= MinLat && la <= MaxLat && lo >= MinLon && lo <= MaxLon)
            {
                if (nodes.ContainsKey(nd.Id!.Value)) continue;
                nodes[nd.Id!.Value] = (la, lo);
                if (rail && nd.Tags is not null && nd.Tags.TryGetValue("railway", out string? rk))
                {
                    if (rk is "station" or "halt" && nd.Tags.TryGetValue("name", out string? sn) && !skipStations.Contains(sn))
                        stationNodes.Add((la, lo, stationNames.GetValueOrDefault(sn, sn)));
                    if (rk == "level_crossing") crossingNodes.Add((la, lo));
                }
                if (nd.Tags is not null && nd.Tags.TryGetValue("name", out string? pn) && pn.Length > 0)
                {
                    if (nd.Tags.TryGetValue("place", out string? pk) && pk is "city" or "town" or "village" or "hamlet")
                        placeNodes.Add((la, lo, pn, pk!));
                    else if (nd.Tags.TryGetValue("natural", out string? nk) && nk is "peak" or "saddle")
                        placeNodes.Add((la, lo, pn, nk!));
                    else if (nd.Tags.TryGetValue("mountain_pass", out string? mp) && mp == "yes")
                        placeNodes.Add((la, lo, pn, "saddle"));
                }
            }
        }
        else if (e.Type == OsmGeoType.Way)
        {
            var w = (Way)e;
            if (w.Id is long wayId && wayNodes.ContainsKey(wayId)) continue;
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
            if (rail)
            {
                string? rw = null, tun = null, br = null, svc = null;
                if (w.Tags is not null)
                {
                    w.Tags.TryGetValue("railway", out rw);
                    w.Tags.TryGetValue("tunnel", out tun);
                    w.Tags.TryGetValue("bridge", out br);
                    w.Tags.TryGetValue("service", out svc);
                }
                if (rw == railKind)
                {
                    roads.Add((w.Id.Value, (name ?? "").Trim()));
                    roadKind.Add((byte)(tun is not null && tun != "no" ? 1 : br is not null && br != "no" ? 2 : 0));
                    roadCost.Add(svc is null ? 1.0 : 4.0);
                    roadWired.Add(w.Tags!.TryGetValue("electrified", out string? el) && el == "contact_line");
                }
                if (rw == "platform") platformWays.Add(w.Id.Value);
                if (hw is not null && br is not null && br != "no") bridgeRoads.Add(w.Id.Value);
            }
            else if (hw is not null && drivable.Contains(hw)) roads.Add((w.Id.Value, ((rf ?? "") + " " + (name ?? "")).Trim()));
            if (nat == "water") waterWays.Add(w.Id.Value);
            if (w.Tags is not null && w.Tags.ContainsKey("building") && w.Nodes[0] == w.Nodes[^1] && w.Nodes.Length >= 4)
            {
                buildingWays.Add(w.Id.Value);
                w.Tags.TryGetValue("building", out string? bk);
                float high = 0f;
                if (w.Tags.TryGetValue("height", out string? ht))
                {
                    string num = new string(ht.TakeWhile(c => char.IsDigit(c) || c == '.').ToArray());
                    if (float.TryParse(num, System.Globalization.CultureInfo.InvariantCulture, out float hv)) high = hv;
                }
                if (high <= 0f && w.Tags.TryGetValue("building:levels", out string? lv)
                    && float.TryParse(lv, System.Globalization.CultureInfo.InvariantCulture, out float levels))
                    high = levels * 3.1f + 1f;
                float bkind = bk switch
                {
                    "house" or "detached" or "semidetached_house" or "bungalow" or "residential" or "farm" => 1f,
                    "terrace" => 2f,
                    "apartments" or "dormitory" or "hotel" => 3f,
                    "industrial" or "warehouse" or "shed" or "garages" or "garage" or "hangar" or "depot" => 4f,
                    "commercial" or "retail" or "office" or "supermarket" or "parking" => 5f,
                    "church" or "chapel" or "cathedral" or "school" or "university" or "college" or "hospital"
                        or "train_station" or "public" or "civic" or "government" => 6f,
                    _ => 0f,
                };
                buildingInfo[w.Id.Value] = (Math.Min(high, 150f), bkind);
            }
            byte cover = Cover.Of(w.Tags);
            if (cover != 0) coverWays.Add((w.Id.Value, cover));
        }
        else if (e.Type == OsmGeoType.Relation)
        {
            var r = (Relation)e;
            if (r.Id is long relId && !seenRelations.Add(relId)) continue;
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
        double m = Geo.Metres(nodes[ns[k]], nodes[ns[k + 1]]) * (rail ? roadCost[i] : 1.0);
        Link(ns[k], ns[k + 1], m, i);
        // A railway's running lines are drawn the way the trains go (on the left, here): against a way costs more,
        // so the line keeps to its own track and the other is always on the same side.
        Link(ns[k + 1], ns[k], rail && roadCost[i] == 1.0 ? m * 1.35 : m, i);
    }
}
if (roundWater > 0)
{
    // The largest water's shore, walked once: a place every so far along it, the last the first again.
    var shores = new List<List<long>>();
    foreach (long id in waterWays)
        if (wayNodes[id][0] == wayNodes[id][^1]) shores.Add(wayNodes[id].ToList());
    foreach (long[] rel in waterRels) shores.AddRange(Geo.Join(rel.Select(id => wayNodes[id]).ToList()));
    double Area(List<long> ring)
    {
        double a = 0.0;
        for (int i = 0; i + 1 < ring.Count; i++)
            a += nodes[ring[i]].Lon * nodes[ring[i + 1]].Lat - nodes[ring[i + 1]].Lon * nodes[ring[i]].Lat;
        return Math.Abs(a);
    }
    var shore = shores.MaxBy(Area)!;
    var cum = new double[shore.Count];
    for (int i = 1; i < shore.Count; i++) cum[i] = cum[i - 1] + Geo.Metres(nodes[shore[i - 1]], nodes[shore[i]]);
    var pts = new List<(double Lat, double Lon)>();
    for (int k = 0; k < roundWater; k++)
    {
        double at = cum[^1] * k / roundWater;
        int i = Array.FindIndex(cum, c => c >= at);
        var sp = nodes[shore[Math.Max(i, 0)]];
        // A place with no road by it (the shore road leaves the water there) is left out.
        if (Geo.Metres(nodes[adj.Keys.MinBy(id => Geo.Metres(nodes[id], sp))], sp) < 150.0) pts.Add(sp);
    }
    pts.Add(pts[0]);
    via = pts.ToArray();
    Console.WriteLine("round the water: shore " + (cum[^1] / 1000.0).ToString("F1") + " km, " + roundWater + " places");
}
var onRef = new HashSet<long>();
if (snapRef.Length > 0)
    foreach (var (id, name) in roads)
        if (name == snapRef || name.StartsWith(snapRef + " "))
            foreach (long nid in wayNodes[id]) onRef.Add(nid);
long Nearest((double Lat, double Lon) p)
{
    long any = adj.Keys.MinBy(id => Geo.Metres(nodes[id], p));
    long pick = any;
    if (onRef.Count > 0)
    {
        long r = onRef.MinBy(id => Geo.Metres(nodes[id], p));
        if (Geo.Metres(nodes[r], p) < 400.0) pick = r;
    }
    Console.WriteLine("  place snapped " + Geo.Metres(nodes[pick], p).ToString("F0") + " m" + (pick == any ? "" : " (to " + snapRef + ")"));
    return pick;
}
var path = new List<long>();
// The kind of the way that reaches each of the path's points (a railway's: 0 open, 1 tunnel, 2 bridge).
var pathKind = new List<byte>();
var names = new List<string>();
bool through = rail && via.Length > 2;
if (through)
{
    // A railway by way of places: one search from end to end that must come within ViaReach of each place in turn,
    // on whichever track. (A leg to a place's nearest point could end on the other track, and the way on from there
    // was by the next crossover and back: the first bake of the Settle line, 49 km for 33.) A train does not turn
    // sharply where two tracks meet: no way on that turns more than 50 degrees.
    const double ViaReach = 90.0;
    int last = via.Length - 2;
    long from = Nearest(via[0]), to = Nearest(via[^1]);
    var viaNear = new HashSet<long>[via.Length];
    for (int k = 1; k <= last; k++)
    {
        viaNear[k] = adj.Keys.Where(id => Geo.Metres(nodes[id], via[k]) < ViaReach).ToHashSet();
        Console.WriteLine("  place " + k + ": " + viaNear[k].Count + " points of track within " + ViaReach + " m");
        if (viaNear[k].Count == 0) return 3;
    }
    var dist = new Dictionary<(long, int), double> { [(from, 0)] = 0.0 };
    var prev = new Dictionary<(long, int), (long Node, int Layer, int Road)>();
    var pq = new PriorityQueue<(long, int), double>();
    pq.Enqueue((from, 0), 0.0);
    var ends = new HashSet<long> { to };
    if (endReach > 0.0)
    {
        foreach (long id in adj.Keys.Where(id => Geo.Metres(nodes[id], via[0]) < endReach))
        {
            dist[(id, 0)] = 0.0;
            pq.Enqueue((id, 0), 0.0);
        }
        ends = adj.Keys.Where(id => Geo.Metres(nodes[id], via[^1]) < endReach).ToHashSet();
        ends.Add(to);
    }
    while (pq.TryDequeue(out var st, out double du))
    {
        var (u, layer) = st;
        if (ends.Contains(u) && layer == last)
        {
            to = u;
            break;
        }
        if (du > dist[st]) continue;
        bool came = prev.TryGetValue(st, out var pu);
        foreach (var (v, m, road) in adj[u])
        {
            if (came)
            {
                var a = nodes[pu.Node];
                var b = nodes[u];
                var c = nodes[v];
                double k = Math.Cos(b.Lat * Math.PI / 180.0);
                double ax = (b.Lon - a.Lon) * k, az = b.Lat - a.Lat, bx = (c.Lon - b.Lon) * k, bz = c.Lat - b.Lat;
                double la = Math.Sqrt(ax * ax + az * az), lb = Math.Sqrt(bx * bx + bz * bz);
                if (la > 1e-9 && lb > 1e-9 && (ax * bx + az * bz) / (la * lb) < 0.64) continue;
            }
            int nl = layer;
            while (nl < last && viaNear[nl + 1].Contains(v)) nl++;
            double nd = du + m;
            if (!dist.TryGetValue((v, nl), out double old) || nd < old)
            {
                dist[(v, nl)] = nd;
                prev[(v, nl)] = (u, layer, road);
                pq.Enqueue((v, nl), nd);
            }
        }
    }
    if (!prev.ContainsKey((to, last)))
    {
        Console.Error.WriteLine("no railway through the places");
        return 3;
    }
    var partNames = new List<string>();
    var walk = (to, last);
    for (; prev.ContainsKey(walk); walk = (prev[walk].Node, prev[walk].Layer))
    {
        path.Add(walk.Item1);
        partNames.Add(roads[prev[walk].Road].Name);
        pathKind.Add(roadKind[prev[walk].Road]);
    }
    from = walk.Item1;
    path.Add(from);
    pathKind.Add(0);
    path.Reverse();
    partNames.Reverse();
    pathKind.Reverse();
    foreach (string nm in partNames)
        if (names.Count == 0 || names[^1] != nm) names.Add(nm);
    Console.WriteLine("through the places: " + (dist[(to, last)] / 1000.0).ToString("F2") + " km (service tracks count four times)");
}
for (int leg = 0; !through && leg + 1 < via.Length; leg++)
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
    var partKind = new List<byte>();
    for (long at = to; at != from; at = prev[at].Node)
    {
        part.Add(at);
        partNames.Add(roads[prev[at].Road].Name);
        partKind.Add(rail ? roadKind[prev[at].Road] : (byte)0);
    }
    part.Add(from);
    partKind.Add(0);
    part.Reverse();
    partNames.Reverse();
    partKind.Reverse();
    if (path.Count > 0)
    {
        part.RemoveAt(0);
        partKind.RemoveAt(0);
    }
    path.AddRange(part);
    pathKind.AddRange(partKind);
    foreach (string nm in partNames)
        if (names.Count == 0 || names[^1] != nm) names.Add(nm);
    Console.WriteLine("leg " + leg + ": " + (dist[to] / 1000.0).ToString("F2") + " km");
}
Console.WriteLine("along: " + string.Join(" > ", names));
// How far a railway's line runs on past each of its two places (a terminus's rails end at its buffers).
double runOnStart = 0.0, runOnEnd = 0.0;
if (rail)
{
    // The line runs on past the first and last stations: the straightest way on, 500 m each end.
    void Extend(bool atEnd)
    {
        double left = 500.0;
        while (left > 0.0)
        {
            long a = atEnd ? path[^1] : path[0], b = atEnd ? path[^2] : path[1];
            var pa = nodes[a];
            var pb = nodes[b];
            long best = -1;
            double bestTurn = 0.6;
            int bestRoad = 0;
            foreach (var (v, m, road) in adj[a])
            {
                if (v == b || path.Contains(v)) continue;
                var pv = nodes[v];
                double h0 = Math.Atan2(pa.Lon - pb.Lon, pa.Lat - pb.Lat), h1 = Math.Atan2(pv.Lon - pa.Lon, pv.Lat - pa.Lat);
                double turn = Math.Abs(Math.IEEERemainder(h1 - h0, 2.0 * Math.PI));
                if (turn < bestTurn)
                {
                    bestTurn = turn;
                    best = v;
                    bestRoad = road;
                }
            }
            if (best < 0) break;
            left -= Geo.Metres(pa, nodes[best]);
            if (atEnd) runOnEnd += Geo.Metres(pa, nodes[best]);
            else runOnStart += Geo.Metres(pa, nodes[best]);
            if (atEnd)
            {
                path.Add(best);
                pathKind.Add(roadKind[bestRoad]);
            }
            else
            {
                path.Insert(0, best);
                pathKind[0] = roadKind[bestRoad];
                pathKind.Insert(0, 0);
            }
        }
    }
    Extend(true);
    Extend(false);
}

var origin = nodes[path[0]];
double mLat = Geo.R * Math.PI / 180.0, mLon = mLat * Math.Cos(origin.Lat * Math.PI / 180.0);
(double X, double Z) Local((double Lat, double Lon) p) => ((p.Lon - origin.Lon) * mLon, -(p.Lat - origin.Lat) * mLat);
(double Lat, double Lon) World(double x, double z) => (origin.Lat - z / mLat, origin.Lon + x / mLon);

// The line every Step metres, its corners rounded a little, its level the land's smoothed along it.
var raw = path.Select(id => Local(nodes[id])).ToList();
var line = new List<(double X, double Z)>();
var kind = new List<byte>();
double carry = 0.0;
for (int i = 0; i + 1 < raw.Count; i++)
{
    double dx = raw[i + 1].X - raw[i].X, dz = raw[i + 1].Z - raw[i].Z, len = Math.Sqrt(dx * dx + dz * dz);
    if (len < 1e-6) continue;
    double t = carry;
    for (; t < len; t += Step)
    {
        line.Add((raw[i].X + dx * t / len, raw[i].Z + dz * t / len));
        kind.Add(pathKind[i + 1]);
    }
    carry = t - len;
}
line = Smooth.Points(line, rail ? 3.0 : 1.6);
using var dem = new Dem(Path.Combine(dataDir, dataSet + ".tif"));
double Land(double x, double z)
{
    var w = World(x, z);
    return dem.Sample(w.Lat, w.Lon);
}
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
    // The water's level: the middle value of the land along its shore (the model is flat across a lake, and a
    // shore point is as often a little inside the flat as outside it).
    var shore = pts.Select(p => Land(p.X, p.Z)).OrderBy(v => v).ToList();
    double lvl = shore[shore.Count / 2];
    lakes.Add(((float)lvl, pts));
}

// --- The road's level -------------------------------------------------------------------------------------------------
double[] level = Smooth.Values(line.Select(p => Land(p.X, p.Z)).ToArray(), 7.0);
int n = line.Count;
// A railway's spans: [kind (1 tunnel, 2 bridge), first point, last point]. A gap of under 20 m between two of a kind
// is closed; a tunnel of under 30 m is a bridge over the line and is left to the roads on bridges.
var spans = new List<int[]>();
if (rail)
{
    for (int k = 1; k <= 2; k++)
    {
        int last = -100;
        for (int i = 0; i < n; i++)
        {
            if (kind[i] != k) continue;
            if (i - last <= 4 && last >= 0)
                for (int j = last + 1; j < i; j++) kind[j] = (byte)k;
            last = i;
        }
    }
    for (int i = 0; i < n;)
    {
        if (kind[i] == 0)
        {
            i++;
            continue;
        }
        int j = i;
        while (j + 1 < n && kind[j + 1] == kind[i]) j++;
        if (kind[i] == 1 && (j - i) * Step < 30.0)
            for (int q = i; q <= j; q++) kind[q] = 0;
        else spans.Add([kind[i], i, j]);
        i = j + 1;
    }
    // The line's level: the land's where the line is in the open, straight from end to end of a tunnel or a bridge,
    // then evened out over 200 m (a railway's gradients are slight; its cuttings and banks make up the difference).
    var open = line.Select(p => Land(p.X, p.Z)).ToArray();
    foreach (int[] sp in spans)
    {
        int back = sp[0] == 2 && (sp[2] - sp[1]) * Step > 60.0 ? 14 : 4;
        int a = Math.Max(sp[1] - back, 0), b = Math.Min(sp[2] + back, n - 1);
        for (int i = a; i <= b; i++) open[i] = open[a] + (open[b] - open[a]) * (i - a) / Math.Max(b - a, 1);
    }
    level = Smooth.Values(Smooth.Values(open, RailEven), RailEven * 0.5);
    foreach (int[] sp in spans)
    {
        double over = 0.0;
        for (int i = sp[1]; i <= sp[2]; i++)
            over = sp[0] == 1 ? Math.Max(over, Land(line[i].X, line[i].Z) - level[i]) : Math.Max(over, level[i] - Land(line[i].X, line[i].Z));
        Console.WriteLine("  " + (sp[0] == 1 ? "tunnel" : "bridge") + " at " + (sp[1] * Step / 1000.0).ToString("F2") + " km, "
            + ((sp[2] - sp[1]) * Step).ToString("F0") + " m long, " + over.ToString("F0") + " m " + (sp[0] == 1 ? "under the hill" : "over the ground"));
    }
}
// Over water (the model is flat across a lake, so the land's level there is the water's): the road on a causeway
// CausewayOver the water, with ramps no steeper than CausewayRamp either side.
const double CausewayOver = 4.5, CausewayRamp = 0.04;
var lift = new double[n];
int wetPoints = 0;
for (int i = 0; i < n; i++)
{
    lift[i] = double.NegativeInfinity;
    foreach (var (lvl, ring) in lakes)
        if (!rail && Geo.Inside(ring, line[i].X, line[i].Z))
        {
            lift[i] = Math.Max(lift[i], lvl + CausewayOver);
            wetPoints++;
        }
}
if (wetPoints > 0)
{
    // Each wet point's level spreads along the road, falling by the ramp: forward, then back.
    var need = (double[])lift.Clone();
    for (int i = 1; i < n; i++) need[i] = Math.Max(need[i], need[i - 1] - CausewayRamp * Step);
    for (int i = n - 2; i >= 0; i--) need[i] = Math.Max(need[i], need[i + 1] - CausewayRamp * Step);
    for (int i = 0; i < n; i++) level[i] = Math.Max(level[i], need[i]);
    level = Smooth.Values(level, 4.0);
    Console.WriteLine("causeway: " + (wetPoints * Step).ToString("F0") + " m of the road is over water");
}
double steepest = 0.0;
for (int i = 0; i + 4 < n; i++) steepest = Math.Max(steepest, Math.Abs(level[i + 4] - level[i]) / (4 * Step));
Console.WriteLine("road: " + (n * Step / 1000.0).ToString("F2") + " km, " + level.Min().ToString("F0") + " to "
    + level.Max().ToString("F0") + " m, steepest " + (steepest * 100.0).ToString("F0") + " %");
// The bends: the tightest, and how much of the road is tighter than 60 m.
{
    double tight = 1e9;
    int under60 = 0;
    for (int i = 2; i + 2 < n; i++)
    {
        double h0 = Math.Atan2(line[i].X - line[i - 2].X, line[i].Z - line[i - 2].Z), h1 = Math.Atan2(line[i + 2].X - line[i].X, line[i + 2].Z - line[i].Z);
        double dh = Math.Abs(Math.IEEERemainder(h1 - h0, 2.0 * Math.PI));
        double r = dh < 1e-6 ? 1e9 : 2.0 * Step / dh;
        if (i * Step > 150.0 && (n - i) * Step > 150.0) tight = Math.Min(tight, r);
        if (r < 60.0) under60++;
        if (r < 30.0 && Environment.GetEnvironmentVariable("HILL_DEBUG") is not null) Console.WriteLine($"  DEBUG kink {i * Step / 1000.0:0.000} km r {r:0}");
    }
    Console.WriteLine("bends: tightest " + tight.ToString("F0") + " m (ends aside), " + (under60 * Step).ToString("F0") + " m tighter than 60 m");
}
// --- Places along the way: [name, kind, metres along, metres to the side] --------------------------------------------------
var places = new List<object[]>();
{
    var seen = new HashSet<string>();
    foreach (var pl in placeNodes)
    {
        var q = Local((pl.Lat, pl.Lon));
        double best = 1e18;
        int bi = 0;
        for (int i = 0; i < n; i += 4)
        {
            double d = (line[i].X - q.X) * (line[i].X - q.X) + (line[i].Z - q.Z) * (line[i].Z - q.Z);
            if (d < best)
            {
                best = d;
                bi = i;
            }
        }
        double reach = pl.Kind is "peak" ? 4000.0 : pl.Kind is "saddle" ? 600.0 : pl.Kind is "hamlet" ? 500.0 : pl.Kind is "village" ? 1200.0 : 2500.0;
        if (Math.Sqrt(best) > reach || !seen.Add(pl.Name)) continue;
        places.Add([pl.Name, pl.Kind, Math.Round(bi * Step), Math.Round(Math.Sqrt(best)), Math.Round(q.X), Math.Round(q.Z)]);
    }
    places = places.OrderBy(o => (double)o[2]).ToList();
    Console.WriteLine("places: " + string.Join(", ", places.Where(o => (string)o[1] != "peak").Select(o => o[0] + " (" + o[1] + ", " + ((double)o[2] / 1000.0).ToString("F1") + " km)")));
    Console.WriteLine("peaks: " + places.Count(o => (string)o[1] == "peak"));
}
// --- A railway's stations, the roads over it, its level crossings ------------------------------------------------------------
var railHead = new Dictionary<string, object>();
sbyte[] besideTracks = [];
// How much wider than a two-track line's the formation is at each point, left then right (metres): the outermost
// track's distance beyond where a two-track line's outer track is on that side.
double[] wider = new double[rail ? line.Count * 2 : 0];
if (rail)
{
    (double D, int I, double Side) OnLine(double x, double z)
    {
        double best = 1e18;
        int bi = 0;
        for (int i = 0; i < n; i++)
        {
            double d = (line[i].X - x) * (line[i].X - x) + (line[i].Z - z) * (line[i].Z - z);
            if (d < best)
            {
                best = d;
                bi = i;
            }
        }
        int a = Math.Max(bi - 1, 0), b = Math.Min(bi + 1, n - 1);
        double tx = line[b].X - line[a].X, tz = line[b].Z - line[a].Z;
        // Right of travel is (-tz, tx): positive when the point is to the right.
        return (Math.Sqrt(best), bi, (x - line[bi].X) * -tz + (z - line[bi].Z) * tx);
    }
    // Stations: [name, the point of the line at its middle, the platform's side (-1 left, 1 right), the platform's
    // first and last points].
    var stations = new List<object[]>();
    var platforms = platformWays.Where(wayNodes.ContainsKey).Select(id => wayNodes[id].Select(nid => Local(nodes[nid])).ToList()).ToList();
    foreach (var st in stationNodes)
    {
        var q = Local((st.Lat, st.Lon));
        var (d, i, _) = OnLine(q.X, q.Z);
        // Within 80 m of the line, or 170 m (a city station's place on the map is its concourse's, far from its
        // outer platforms); not on the 500 m the line runs on past its ends (a terminus, where the line cannot run
        // on: not within 45 m of the buffers).
        double keepStart = runOnStart > 250.0 ? 300.0 : terminusKeep, keepEnd = runOnEnd > 250.0 ? 300.0 : terminusKeep;
        if (d > 170.0 || stations.Any(o => (string)o[0] == st.Name) || i * Step < keepStart || (n - 1 - i) * Step < keepEnd) continue;
        // The platform: the mapped one nearest the line within 250 m of the station along it; its side and its
        // extent along the line. Else 120 m on the left.
        int plat = -1, i0 = i - 12, i1 = i + 12;
        double bestD = 12.0;
        foreach (var pf in platforms)
        {
            double cx = pf.Average(v => v.X), cz = pf.Average(v => v.Z);
            var (pd, pi, ps) = OnLine(cx, cz);
            if (Math.Abs(pi - i) * Step > 250.0 || pd > bestD) continue;
            bestD = pd;
            plat = ps > 0.0 ? 1 : -1;
            var along = pf.Select(v => OnLine(v.X, v.Z).I).ToList();
            i0 = along.Min();
            i1 = along.Max();
        }
        if ((i1 - i0) * Step < 60.0)
        {
            int mid = (i0 + i1) / 2;
            i0 = mid - 10;
            i1 = mid + 10;
        }
        i0 = Math.Max(i0, 4);
        i1 = Math.Min(i1, n - 5);
        // Every platform there: [metres right of our track (tenths), its first and last points, its half width
        // (tenths)], nearest first.
        var all = new List<int[]>();
        foreach (var pf in platforms)
        {
            var on = pf.Select(v => OnLine(v.X, v.Z)).ToList();
            double c = on.Average(o => (double)o.I);
            if (Math.Abs(c - i) * Step > 300.0 || on.Min(o => o.D) > 45.0) continue;
            double lo = on.Min(o => o.Side / (2.0 * Step)), hi = on.Max(o => o.Side / (2.0 * Step));
            int p0 = on.Min(o => o.I), p1 = on.Max(o => o.I);
            if ((p1 - p0) * Step < 40.0) continue;
            all.Add([(int)Math.Round((lo + hi) * 5.0), Math.Max(p0, 4), Math.Min(p1, n - 5), (int)Math.Round(Math.Max((hi - lo) * 5.0, 15.0))]);
        }
        all = all.OrderBy(o => Math.Abs(o[0])).ToList();
        stations.Add([st.Name, (i0 + i1) / 2, plat, i0, i1, all]);
    }
    stations = stations.OrderBy(o => (int)o[1]).ToList();
    Console.WriteLine("platforms: " + string.Join(", ", stations.Select(o => o[0] + " " + ((List<int[]>)o[5]).Count)));
    // The other tracks beside ours at each point: up to eight, metres right of ours in quarters (0: none), nearest
    // first; and where ours has wires over it.
    var segs = new List<(double Ax, double Az, double Bx, double Bz, bool Wired)>();
    var segHash = new Dictionary<(int, int), List<int>>();
    for (int r = 0; r < roads.Count; r++)
    {
        long[] ns = wayNodes[roads[r].Id];
        for (int k = 0; k + 1 < ns.Length; k++)
        {
            var a = Local(nodes[ns[k]]);
            var b = Local(nodes[ns[k + 1]]);
            double len = Math.Sqrt((b.X - a.X) * (b.X - a.X) + (b.Z - a.Z) * (b.Z - a.Z));
            if (len < 0.01) continue;
            segs.Add((a.X, a.Z, b.X, b.Z, roadWired[r]));
            for (double t = 0.0; t <= len; t += 20.0)
            {
                var key = ((int)Math.Floor((a.X + (b.X - a.X) * t / len) / 50.0), (int)Math.Floor((a.Z + (b.Z - a.Z) * t / len) / 50.0));
                if (!segHash.TryGetValue(key, out var l)) segHash[key] = l = [];
                if (l.Count == 0 || l[^1] != segs.Count - 1) l.Add(segs.Count - 1);
            }
        }
    }
    var beside = new sbyte[n * 8];
    var wired = new bool[n];
    int most = 0;
    for (int i = 0; i < n; i++)
    {
        int a = Math.Max(i - 1, 0), b = Math.Min(i + 1, n - 1);
        double tx = line[b].X - line[a].X, tz = line[b].Z - line[a].Z, tl = Math.Sqrt(tx * tx + tz * tz);
        tx /= tl;
        tz /= tl;
        double rx = -tz, rz = tx, px = line[i].X, pz = line[i].Z;
        var offs = new List<double>();
        int cx = (int)Math.Floor(px / 50.0), cz = (int)Math.Floor(pz / 50.0);
        var seen = new HashSet<int>();
        for (int u = cx - 1; u <= cx + 1; u++)
            for (int v = cz - 1; v <= cz + 1; v++)
                if (segHash.TryGetValue((u, v), out var l))
                    foreach (int si in l)
                    {
                        if (!seen.Add(si)) continue;
                        var sg = segs[si];
                        double dx = sg.Bx - sg.Ax, dz = sg.Bz - sg.Az, dl = Math.Sqrt(dx * dx + dz * dz);
                        if (Math.Abs((dx * tx + dz * tz) / dl) < 0.9) continue;
                        // Where the segment crosses the line through the point across the track.
                        double den = dx * tx + dz * tz;
                        double along = ((px - sg.Ax) * tx + (pz - sg.Az) * tz) / den;
                        if (along < 0.0 || along > 1.0) continue;
                        double off = (sg.Ax + dx * along - px) * rx + (sg.Az + dz * along - pz) * rz;
                        if (Math.Abs(off) < 1.7)
                        {
                            wired[i] |= sg.Wired;
                            continue;
                        }
                        if (Math.Abs(off) <= 31.0 && !offs.Any(o => Math.Abs(o - off) < 1.6)) offs.Add(off);
                    }
        offs = offs.OrderBy(Math.Abs).Take(8).ToList();
        most = Math.Max(most, offs.Count);
        for (int k = 0; k < offs.Count; k++) beside[i * 8 + k] = (sbyte)Math.Clamp((int)Math.Round(offs[k] * 4.0), -126, 126);
    }
    var wires = new List<int[]>();
    for (int i = 0; i < n;)
    {
        if (!wired[i])
        {
            i++;
            continue;
        }
        int j = i;
        // A gap of under 100 m is wired too (a junction's own short ways).
        while (true)
        {
            int k = j + 1;
            while (k < n && k - j <= 20 && !wired[k]) k++;
            if (k < n && wired[k]) j = k;
            else break;
        }
        if ((j - i) * Step > 200.0) wires.Add([i, j]);
        i = j + 1;
    }
    Console.WriteLine("tracks beside ours: up to " + most + "; wires over " + string.Join(", ", wires.Select(w => (w[0] * Step / 1000.0).ToString("F1") + "-" + (w[1] * Step / 1000.0).ToString("F1") + " km")));
    railHead["wires"] = wires;
    besideTracks = beside;
    // The formation's extra width: the second track is on the side away from the first station's platform, 3.4 m
    // off. Not in a tunnel (a bore is two tracks wide). The widest within 40 m, then eased.
    double otherSide = stations.Count > 0 ? -Math.Sign((int)stations[0][2]) : -1.0;
    var rawWide = new double[n * 2];
    for (int i = 0; i < n; i++)
    {
        if (kind[i] == 1) continue;
        for (int k = 0; k < 8 && beside[i * 8 + k] != 0; k++)
        {
            double off = beside[i * 8 + k] / 4.0;
            int sd = off < 0.0 ? 0 : 1;
            double std = (sd == 0 ? -1.0 : 1.0) == otherSide ? 3.4 : 0.0;
            if (Math.Abs(off) - std > 1.2) rawWide[i * 2 + sd] = Math.Max(rawWide[i * 2 + sd], Math.Abs(off) - std);
        }
    }
    for (int sd = 0; sd < 2; sd++)
    {
        var w = new double[n];
        for (int i = 0; i < n; i++)
        {
            // In a tunnel none, and it narrows to none over the 40 m before a mouth.
            bool bore = false;
            for (int j = Math.Max(i - 8, 0); j <= Math.Min(i + 8, n - 1); j++)
            {
                w[i] = Math.Max(w[i], rawWide[j * 2 + sd]);
                bore |= kind[j] == 1;
            }
            if (bore) w[i] = 0.0;
        }
        w = Smooth.Values(w, 3.0);
        for (int i = 0; i < n; i++) wider[i * 2 + sd] = Math.Round(w[i] * 4.0) / 4.0;
    }
    Console.WriteLine("the formation is wider than two tracks' for " + (Enumerable.Range(0, n).Count(i => wider[i * 2] + wider[i * 2 + 1] > 0.5) * Step / 1000.0).ToString("F1")
        + " km, by up to " + wider.Max().ToString("F1") + " m a side");
    Console.WriteLine("stations: " + string.Join(", ", stations.Select(o => o[0] + " (" + ((int)o[1] * Step / 1000.0).ToString("F1") + " km, "
        + ((int)o[2] < 0 ? "left" : "right") + ", " + (((int)o[4] - (int)o[3]) * Step).ToString("F0") + " m)")));
    // Roads on bridges that cross the line where it is in the open: [the point of the line, the road's bearing
    // against the line's (degrees; 90 is square across)].
    var over = new List<object[]>();
    foreach (long id in bridgeRoads)
    {
        if (!wayNodes.TryGetValue(id, out long[]? ns)) continue;
        for (int k = 0; k + 1 < ns.Length; k++)
        {
            var a = Local(nodes[ns[k]]);
            var b = Local(nodes[ns[k + 1]]);
            var (d0, i0, s0) = OnLine(a.X, a.Z);
            var (d1, i1, s1) = OnLine(b.X, b.Z);
            if (Math.Sign(s0) == Math.Sign(s1) || Math.Abs(i0 - i1) > 12 || d0 > 80.0 || d1 > 80.0) continue;
            int i = (i0 + i1) / 2;
            if (kind[i] != 0 || over.Any(o => Math.Abs((int)o[0] - i) < 8)) continue;
            int la = Math.Max(i - 1, 0), lb = Math.Min(i + 1, n - 1);
            double ang = Math.Atan2(b.Z - a.Z, b.X - a.X) - Math.Atan2(line[lb].Z - line[la].Z, line[lb].X - line[la].X);
            double deg = Math.Abs(Math.IEEERemainder(ang, Math.PI)) * 180.0 / Math.PI;
            over.Add([i, Math.Round(Math.Clamp(deg, 50.0, 130.0))]);
        }
    }
    over = over.OrderBy(o => (int)o[0]).ToList();
    Console.WriteLine("roads over the line: " + over.Count + " (" + string.Join(", ", over.Select(o => ((int)o[0] * Step / 1000.0).ToString("F1"))) + " km)");
    var crossings = new List<int>();
    foreach (var c in crossingNodes)
    {
        var q = Local(c);
        var (d, i, _) = OnLine(q.X, q.Z);
        if (d < 8.0 && kind[i] == 0) crossings.Add(i);
    }
    crossings.Sort();
    Console.WriteLine("level crossings: " + crossings.Count);
    double steep = 0.0, cut = 0.0, fill = 0.0;
    int steepAt = 0, cutAt = 0, fillAt = 0;
    for (int i = 0; i + 20 < n; i++)
    {
        double g = Math.Abs(level[i + 20] - level[i]) / (20 * Step);
        if (g > steep)
        {
            steep = g;
            steepAt = i;
        }
        if (kind[i] != 0) continue;
        double dh = Land(line[i].X, line[i].Z) - level[i];
        if (dh > cut)
        {
            cut = dh;
            cutAt = i;
        }
        if (-dh > fill)
        {
            fill = -dh;
            fillAt = i;
        }
    }
    Console.WriteLine("the line's steepest 100 m: 1 in " + (1.0 / Math.Max(steep, 1e-6)).ToString("F0") + " at " + (steepAt * Step / 1000.0).ToString("F1")
        + " km; deepest cutting " + cut.ToString("F0") + " m at " + (cutAt * Step / 1000.0).ToString("F1") + " km, highest bank " + fill.ToString("F0")
        + " m at " + (fillAt * Step / 1000.0).ToString("F1") + " km");
    railHead["spans"] = spans;
    railHead["stations"] = stations;
    railHead["over"] = over;
    railHead["crossings"] = crossings;
}
if (dry) return 0;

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
(double D, int I) NearRoad(double x, double z, int cells = 1)
{
    int cx = (int)Math.Floor(x / 50.0), cz = (int)Math.Floor(z / 50.0);
    double best = 1e18;
    int bi = -1;
    for (int a = cx - cells; a <= cx + cells; a++)
        for (int b = cz - cells; b <= cz + cells; b++)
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
// A railway's cutting or bank at a distance from the line: the land's own height, no steeper from the formation's
// edge (9 m out) than a cutting's side or a bank's stands.
const double SideReach = 27.0;
// The formation's extra width at the line's point i on the side a place is.
double Wider(int i, double x, double z)
{
    if (wider.Length == 0) return 0.0;
    int a = Math.Max(i - 1, 0), b = Math.Min(i + 1, line.Count - 1);
    double tx = line[b].X - line[a].X, tz = line[b].Z - line[a].Z;
    return wider[i * 2 + ((x - line[i].X) * -tz + (z - line[i].Z) * tx > 0.0 ? 1 : 0)];
}
double RailSide(double h, double d, double bed) => Math.Clamp(h, bed - (d - 9.0) * 0.6, bed + (d - 9.0) * 0.85);
double[] sideAt = [12.0, 17.0, 22.0, 27.0];
// The land's height: the elevation model's, and under and beside the road a bench cut a little below the road's
// level, so the road's own strip (hillroad.gd) is all that shows there.
const double BenchFull = 9.0, BenchEnd = 24.0, BenchDrop = 1.2;
double Height(double x, double z)
{
    double h = Land(x, z);
    if (rail)
    {
        // A railway's formation is level across 9 m either side; beyond it a cutting's side or a bank's, no steeper
        // than they stand. Over a tunnel the hill is left (and heaped a little where it is thin); under a bridge
        // the ground is left.
        var (dr, ir) = NearRoad(x, z, 2);
        if (ir < 0) return h;
        dr = Math.Max(dr - Wider(ir, x, z), 0.0);
        if (kind[ir] == 1) return dr < 18.0 ? Math.Max(h, level[ir] + 9.0 - Math.Max(0.0, dr - 8.0)) : h;
        if (kind[ir] == 2) return dr < 7.0 ? Math.Min(h, level[ir] - 2.2) : h;
        double bed = level[ir] - 0.7;
        if (dr <= 9.0) return bed - 0.5;
        // Within SideReach the cutting's side and the bank's are the line's own strip (the "sides" section, a
        // point every 5 m: the land's 10 m grid is too coarse to stand that near a train), and the land lies
        // under it.
        double r = RailSide(h, dr, bed);
        return dr < SideReach ? Math.Min(r - 1.2, bed - 0.5) : r;
    }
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
// A railway's sides: the cutting's or the bank's height 12, 17, 22 and 27 m out, left then right of the way the
// points run (not a number in a tunnel or on a bridge).
var sides = new float[rail ? n * 8 : 0];
if (rail)
    for (int i = 0; i < n; i++)
    {
        int a = Math.Max(i - 1, 0), b = Math.Min(i + 1, n - 1);
        double tx = line[b].X - line[a].X, tz = line[b].Z - line[a].Z, tl = Math.Max(Math.Sqrt(tx * tx + tz * tz), 1e-6);
        double rx = -tz / tl, rz = tx / tl;
        for (int sd = 0; sd < 2; sd++)
            for (int k = 0; k < 4; k++)
            {
                double o = (sideAt[k] + wider[i * 2 + sd]) * (sd == 0 ? -1.0 : 1.0);
                sides[i * 8 + sd * 4 + k] = kind[i] != 0 ? float.NaN
                    : (float)RailSide(Land(line[i].X + rx * o, line[i].Z + rz * o), sideAt[k], level[i] - 0.7);
            }
    }
// Colour.
int colW = (int)(farW * Far / ColourCell), colH = (int)(farH * Far / ColourCell);
var colour = new byte[colW * colH * 3];
using (var col = new SurroundColour(Path.Combine(dataDir, dataSet + ".surroundcolour")))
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

lakes.RemoveAll(l => l.Ring.All(p => p.X < x0 || p.Z < z0 || p.X > x0 + farW * Far || p.Z > z0 + farH * Far));
Console.WriteLine("waters on the land: " + lakes.Count);

// --- Buildings within BuildingReach of the road: a box each (middle, half length, half depth, the long side's bearing) -----
const double BuildingReach = 260.0;
var buildings = new List<float[]>();
foreach (long id in buildingWays)
{
    var pts = wayNodes[id].Select(nid => Local(nodes[nid])).ToList();
    pts.RemoveAt(pts.Count - 1);
    double cx = pts.Average(q => q.X), cz = pts.Average(q => q.Z);
    var (dRoad, iRoad) = NearRoad(cx, cz, 6);
    if (iRoad < 0 || dRoad > BuildingReach) continue;
    // The longest wall gives the bearing; the box is the footprint's extent along and across it.
    double bestLen = 0.0, ang = 0.0;
    for (int k = 0; k < pts.Count; k++)
    {
        var a = pts[k];
        var b = pts[(k + 1) % pts.Count];
        double len = Math.Sqrt((b.X - a.X) * (b.X - a.X) + (b.Z - a.Z) * (b.Z - a.Z));
        if (len > bestLen)
        {
            bestLen = len;
            ang = Math.Atan2(b.Z - a.Z, b.X - a.X);
        }
    }
    double ca = Math.Cos(ang), sa = Math.Sin(ang), u0 = 1e18, u1 = -1e18, v0 = 1e18, v1 = -1e18;
    foreach (var q in pts)
    {
        double u = (q.X - cx) * ca + (q.Z - cz) * sa, v = -(q.X - cx) * sa + (q.Z - cz) * ca;
        u0 = Math.Min(u0, u);
        u1 = Math.Max(u1, u);
        v0 = Math.Min(v0, v);
        v1 = Math.Max(v1, v);
    }
    double hu = (u1 - u0) * 0.5, hv = (v1 - v0) * 0.5;
    if (hu < 1.5 || hv < 1.5 || hu > (rail ? 110.0 : 60.0) || hv > (rail ? 110.0 : 60.0)) continue;
    double mu = (u0 + u1) * 0.5, mv = (v0 + v1) * 0.5;
    double bx = cx + mu * ca - mv * sa, bz = cz + mu * sa + mv * ca;
    // Not on the road itself (a mapped bridge, a toll house drawn across the carriageway).
    if (NearRoad(bx, bz).D < Math.Min(hu, hv) + 4.0) continue;
    var info = buildingInfo.GetValueOrDefault(id);
    buildings.Add([(float)bx, (float)bz, (float)hu, (float)hv, (float)ang, (float)Land(bx, bz), info.High, info.Kind]);
}
Console.WriteLine("buildings: " + buildings.Count);
// Where the map names no land use but buildings stand about, the land is built on (a city's middle is seldom drawn
// as a land use; its yards, streets and car parks are not meadow): three within 45 m, or ten within 135 m.
{
    var perCell = new int[colW * colH];
    foreach (float[] bd in buildings)
    {
        int ci = (int)Math.Floor((bd[0] - x0) / ColourCell), cj = (int)Math.Floor((bd[1] - z0) / ColourCell);
        if (ci >= 0 && cj >= 0 && ci < colW && cj < colH) perCell[cj * colW + ci]++;
    }
    int made = 0;
    var builtNow = new List<int>();
    for (int j = 4; j + 4 < colH; j++)
        for (int i = 4; i + 4 < colW; i++)
        {
            if (coverGrid[j * colW + i] != 0) continue;
            int nearby = 0, about = 0;
            for (int dj = -4; dj <= 4; dj++)
                for (int di = -4; di <= 4; di++)
                {
                    int c = perCell[(j + dj) * colW + i + di];
                    about += c;
                    if (Math.Abs(dj) <= 1 && Math.Abs(di) <= 1) nearby += c;
                }
            if (nearby >= 3 || about >= 10) builtNow.Add(j * colW + i);
        }
    foreach (int c in builtNow) coverGrid[c] = Cover.Built;
    made = builtNow.Count;
    Console.WriteLine("built on by its buildings: " + made + " cells");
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
if (rail)
{
    offsets["sides"] = payload.Position;
    foreach (float f in sides) bw.Write(f);
    bw.Flush();
}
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
if (besideTracks.Length > 0)
{
    offsets["beside"] = payload.Position;
    bw.Write((byte[])(Array)besideTracks);
    bw.Flush();
    // The formation's extra width, left then right, in quarter metres.
    offsets["wider"] = payload.Position;
    foreach (double w in wider) bw.Write((byte)Math.Clamp(Math.Round(w * 4.0), 0.0, 255.0));
    bw.Flush();
}
offsets["buildings"] = payload.Position;
foreach (float[] bd in buildings)
    foreach (float f in bd) bw.Write(f);
bw.Flush();
var header = new Dictionary<string, object>
{
    ["route"] = routeName, ["buildings"] = buildings.Count, ["building_floats"] = 8, ["places"] = places, ["along"] = names,
    ["origin_lat"] = Math.Round(origin.Lat, 6), ["origin_lon"] = Math.Round(origin.Lon, 6),
    ["points"] = n, ["step"] = Step, ["x0"] = x0, ["z0"] = z0,
    ["far_w"] = farW, ["far_h"] = farH, ["far_cell"] = Far,
    ["tiles"] = nearList.Count, ["tile_cells"] = TileCells, ["fine_cell"] = Fine,
    ["colour_w"] = colW, ["colour_h"] = colH, ["colour_cell"] = ColourCell,
    ["lakes"] = lakes.Count, ["height_unit"] = 0.1, ["offsets"] = offsets,
    ["rail"] = railHead,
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
        if (use is "residential" or "farmyard" or "commercial" or "retail" or "industrial" or "railway" or "brownfield"
            or "construction" or "garages" or "depot") return Built;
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

    /// <summary>Whether a point is inside a ring (even-odd).</summary>
    public static bool Inside(List<(double X, double Z)> ring, double x, double z)
    {
        bool inside = false;
        for (int i = 0, j = ring.Count - 1; i < ring.Count; j = i++)
        {
            var a = ring[i];
            var b = ring[j];
            if ((a.Z > z) != (b.Z > z) && x < (b.X - a.X) * (z - a.Z) / (b.Z - a.Z) + a.X) inside = !inside;
        }
        return inside;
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
