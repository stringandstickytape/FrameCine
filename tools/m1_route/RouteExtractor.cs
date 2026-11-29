using System.Buffers.Binary;
using System.Globalization;
using System.Text;
using System.Text.Json;
using BitMiracle.LibTiff.Classic;
using OsmSharp;
using OsmSharp.Streams;
using OsmSharp.Tags;

namespace M1Baker;

internal static class OsmTagExt
{
    public static string GetValueOrDefault(this TagsCollectionBase tags, string key, string fallback = "") =>
        tags.TryGetValue(key, out string? v) && v is not null ? v : fallback;
}

public sealed record RouteJunction(
    int Index,
    string Ref,
    string Name,
    double SMetres,
    double Lat,
    double Lon,
    string NbExitDest,
    string NbExitRef,
    string SbExitDest,
    string SbExitRef);

public sealed record RouteOverbridge(
    double SMetres,
    float WidthM,
    float SkewDeg,
    string Kind,
    string Name);

public sealed record RouteSkylineItem(
    double SMetres,
    float LateralM,
    string Kind,
    float HeightM);

public sealed record RouteLandmark(
    string Id,
    string Name,
    double SMetres,
    float LateralM,
    string Kind);

public sealed record RouteServiceArea(
    string Name,
    double SMetres,
    string Side,
    bool BridgeCafe);

public sealed class RouteExtractor
{
    private const double MinLat = 51.54, MaxLat = 53.88;
    private const double MinLon = -1.75, MaxLon = -0.15;
    private const double StepM = 100.0;
    private static readonly double[] LateralOffsets = [-600, -350, -180, -85, -32, 0, 32, 85, 180, 350, 600];

    private sealed class M1WayInfo
    {
        public long Id;
        public long[] Nodes = [];
        public bool Lit;
        public int Lanes = 3;
        public bool Bridge;
        public bool Oneway = true;
        public string Name = "";
    }

    private sealed class BridgeWayInfo
    {
        public long Id;
        public long[] Nodes = [];
        public string Kind = "road";
        public string Name = "";
        public float WidthM = 12f;
    }

    private sealed class LinkWayInfo
    {
        public long Id;
        public long[] Nodes = [];
        public string Dest = "";
        public string DestRef = "";
        public string Ref = "";
    }

    private sealed class AreaWayInfo
    {
        public long[] Nodes = [];
        public string Kind = ""; // "wood" | "urban"
    }

    private sealed class SpecialNode
    {
        public long Id;
        public double Lat;
        public double Lon;
        public string Kind = ""; // "junction" | "pylon" | "cooling_tower" | "chimney" | "mast" | "turbine"
        public string Ref = "";
        public string Name = "";
        public float HeightM;
    }

    public static void Run(string dataDir, string outDir)
    {
        string pbfPath = Path.Combine(dataDir, "great-britain-260322.osm.pbf");
        string tifPath = Path.Combine(dataDir, "eng-wal-30m-geo.tif");
        string colPath = Path.Combine(dataDir, "eng-wal-30m-geo.surroundcolour");

        Console.WriteLine($"[RouteExtractor] PBF: {pbfPath}");
        Console.WriteLine($"[RouteExtractor] DEM: {tifPath}");
        Console.WriteLine($"[RouteExtractor] COL: {colPath}");

        var m1Ways = new List<M1WayInfo>();
        var linkWays = new List<LinkWayInfo>();
        var bridgeWays = new List<BridgeWayInfo>();
        var areaWays = new List<AreaWayInfo>();
        var specialNodes = new List<SpecialNode>();
        var neededNodes = new HashSet<long>();

        Console.WriteLine("[RouteExtractor] Pass 1: scanning OSM ways & special nodes...");
        var sw = System.Diagnostics.Stopwatch.StartNew();
        using (var fs = File.OpenRead(pbfPath))
        {
            var source = new PBFOsmStreamSource(fs);
            foreach (var elem in source)
            {
                if (elem.Type == OsmGeoType.Node)
                {
                    var n = (Node)elem;
                    if (n.Latitude is null || n.Longitude is null) continue;
                    double lat = n.Latitude.Value, lon = n.Longitude.Value;
                    if (lat < MinLat || lat > MaxLat || lon < MinLon || lon > MaxLon) continue;
                    var tags = n.Tags;
                    if (tags is null || tags.Count == 0) continue;

                    if (tags.TryGetValue("highway", out string? hw) && hw == "motorway_junction")
                    {
                        specialNodes.Add(new SpecialNode
                        {
                            Id = n.Id!.Value, Lat = lat, Lon = lon, Kind = "junction",
                            Ref = tags.GetValueOrDefault("ref", ""),
                            Name = tags.GetValueOrDefault("name", "")
                        });
                    }
                    else if (tags.TryGetValue("power", out string? pwr) && pwr == "tower")
                    {
                        specialNodes.Add(new SpecialNode
                        {
                            Id = n.Id!.Value, Lat = lat, Lon = lon, Kind = "pylon", HeightM = 46f
                        });
                    }
                    else if (tags.TryGetValue("man_made", out string? mm))
                    {
                        if (mm == "cooling_tower")
                            specialNodes.Add(new SpecialNode { Id = n.Id!.Value, Lat = lat, Lon = lon, Kind = "cooling_tower", HeightM = 114f });
                        else if (mm == "chimney")
                            specialNodes.Add(new SpecialNode { Id = n.Id!.Value, Lat = lat, Lon = lon, Kind = "chimney", HeightM = 65f });
                        else if (mm == "mast" || mm == "tower")
                        {
                            float h = ParseHeight(tags.GetValueOrDefault("height", ""), 40f);
                            if (h >= 35f || tags.GetValueOrDefault("name", "").Contains("Emley", StringComparison.OrdinalIgnoreCase))
                                specialNodes.Add(new SpecialNode { Id = n.Id!.Value, Lat = lat, Lon = lon, Kind = "mast", Name = tags.GetValueOrDefault("name", ""), HeightM = Math.Max(h, 45f) });
                        }
                    }
                    else if (tags.TryGetValue("generator:source", out string? gs) && gs == "wind")
                    {
                        specialNodes.Add(new SpecialNode { Id = n.Id!.Value, Lat = lat, Lon = lon, Kind = "turbine", HeightM = ParseHeight(tags.GetValueOrDefault("height", ""), 85f) });
                    }
                }
                else if (elem.Type == OsmGeoType.Way)
                {
                    var w = (Way)elem;
                    if (w.Nodes is null || w.Nodes.Length < 2 || w.Tags is null || w.Tags.Count == 0) continue;
                    var tags = w.Tags;

                    if (tags.TryGetValue("highway", out string? hw))
                    {
                        if (hw == "motorway" && IsM1Ref(tags.GetValueOrDefault("ref", "")))
                        {
                            var info = new M1WayInfo
                            {
                                Id = w.Id!.Value,
                                Nodes = w.Nodes,
                                Lit = tags.GetValueOrDefault("lit", "") is "yes" or "24/7" or "automatic",
                                Lanes = ParseInt(tags.GetValueOrDefault("lanes", "3"), 3),
                                Bridge = tags.GetValueOrDefault("bridge", "") is "yes" or "viaduct",
                                Oneway = tags.GetValueOrDefault("oneway", "yes") != "no",
                                Name = tags.GetValueOrDefault("name", "")
                            };
                            m1Ways.Add(info);
                            foreach (long nid in w.Nodes) neededNodes.Add(nid);
                            continue;
                        }
                        if (hw == "motorway_link")
                        {
                            string dest = tags.GetValueOrDefault("destination", "");
                            string destRef = tags.GetValueOrDefault("destination:ref", "");
                            string r = tags.GetValueOrDefault("ref", "");
                            if (dest.Length > 0 || destRef.Length > 0)
                            {
                                linkWays.Add(new LinkWayInfo { Id = w.Id!.Value, Nodes = w.Nodes, Dest = dest, DestRef = destRef, Ref = r });
                                neededNodes.Add(w.Nodes[0]);
                                neededNodes.Add(w.Nodes[^1]);
                            }
                            continue;
                        }
                        if (tags.GetValueOrDefault("bridge", "") is "yes" or "viaduct"
                            || ParseInt(tags.GetValueOrDefault("layer", "0"), 0) > 0)
                        {
                            string kind = hw is "footway" or "bridleway" or "cycleway" or "path" ? "foot" : "road";
                            float width = kind == "foot" ? 5.5f : hw is "trunk" or "primary" ? 18f : 12.5f;
                            bridgeWays.Add(new BridgeWayInfo
                            {
                                Id = w.Id!.Value,
                                Nodes = w.Nodes,
                                Kind = kind,
                                Name = tags.GetValueOrDefault("name", tags.GetValueOrDefault("ref", "")),
                                WidthM = width
                            });
                            foreach (long nid in w.Nodes) neededNodes.Add(nid);
                        }
                    }
                    else if (tags.TryGetValue("railway", out string? rw) && rw is "rail" or "light_rail"
                        && (tags.GetValueOrDefault("bridge", "") is "yes" or "viaduct" || ParseInt(tags.GetValueOrDefault("layer", "0"), 0) > 0))
                    {
                        bridgeWays.Add(new BridgeWayInfo
                        {
                            Id = w.Id!.Value, Nodes = w.Nodes, Kind = "rail",
                            Name = tags.GetValueOrDefault("name", "Railway"), WidthM = 11f
                        });
                        foreach (long nid in w.Nodes) neededNodes.Add(nid);
                    }
                    else if ((tags.TryGetValue("natural", out string? nat) && nat == "wood")
                             || (tags.TryGetValue("landuse", out string? lu) && (lu == "forest" || lu == "residential" || lu == "industrial" || lu == "commercial")))
                    {
                        string ak = (tags.GetValueOrDefault("natural", "") == "wood" || tags.GetValueOrDefault("landuse", "") == "forest")
                            ? "wood" : "urban";
                        // Only keep first & mid node for fast bbox/centroid filtering
                        long n0 = w.Nodes[0], nm = w.Nodes[w.Nodes.Length / 2];
                        areaWays.Add(new AreaWayInfo { Nodes = [n0, nm], Kind = ak });
                        neededNodes.Add(n0);
                        neededNodes.Add(nm);
                    }
                }
            }
        }
        Console.WriteLine($"[RouteExtractor] Pass 1 done in {sw.Elapsed.TotalSeconds:F1}s: {m1Ways.Count} M1 ways, {linkWays.Count} links, {bridgeWays.Count} bridges, {specialNodes.Count} special nodes, {neededNodes.Count} needed node coords.");

        Console.WriteLine("[RouteExtractor] Pass 2: reading node coordinates...");
        sw.Restart();
        var nodeCoords = new Dictionary<long, (double Lat, double Lon)>(neededNodes.Count);
        using (var fs = File.OpenRead(pbfPath))
        {
            var source = new PBFOsmStreamSource(fs);
            foreach (var elem in source)
            {
                if (elem.Type != OsmGeoType.Node) break; // Nodes always precede Ways in Geofabrik PBF
                var n = (Node)elem;
                if (n.Id is long id && neededNodes.Contains(id) && n.Latitude is double lat && n.Longitude is double lon)
                {
                    nodeCoords[id] = (lat, lon);
                }
            }
        }
        Console.WriteLine($"[RouteExtractor] Pass 2 done in {sw.Elapsed.TotalSeconds:F1}s: resolved {nodeCoords.Count} nodes.");

        // Stitch M1 Northbound carriageway from J1 Staples Corner (51.568, -0.228) to J48 Aberford (53.835, -1.351)
        var rawPoints = StitchM1Northbound(m1Ways, nodeCoords);
        Console.WriteLine($"[RouteExtractor] Stitched M1 Northbound: {rawPoints.Count} raw vertices.");

        // Compute cumulative arc length
        var rawS = new double[rawPoints.Count];
        for (int i = 1; i < rawPoints.Count; i++)
            rawS[i] = rawS[i - 1] + HaversineM(rawPoints[i - 1].Lat, rawPoints[i - 1].Lon, rawPoints[i].Lat, rawPoints[i].Lon);
        double totalLenM = rawS[^1];
        Console.WriteLine($"[RouteExtractor] Total M1 length: {totalLenM / 1000.0:F2} km (start {rawPoints[0].Lat:F4},{rawPoints[0].Lon:F4} -> end {rawPoints[^1].Lat:F4},{rawPoints[^1].Lon:F4})");

        // Resample uniformly every 100 m
        int nSamples = (int)Math.Floor(totalLenM / StepM) + 1;
        var sLat = new double[nSamples];
        var sLon = new double[nSamples];
        var sLit = new bool[nSamples];
        var sLanes = new byte[nSamples];
        var sBridge = new bool[nSamples];

        int cursor = 0;
        for (int i = 0; i < nSamples; i++)
        {
            double s = i * StepM;
            while (cursor + 1 < rawS.Length - 1 && rawS[cursor + 1] < s) cursor++;
            double span = Math.Max(1e-6, rawS[cursor + 1] - rawS[cursor]);
            double t = Math.Clamp((s - rawS[cursor]) / span, 0.0, 1.0);
            sLat[i] = rawPoints[cursor].Lat + (rawPoints[cursor + 1].Lat - rawPoints[cursor].Lat) * t;
            sLon[i] = rawPoints[cursor].Lon + (rawPoints[cursor + 1].Lon - rawPoints[cursor].Lon) * t;
            sLit[i] = rawPoints[cursor].Lit;
            sLanes[i] = (byte)Math.Clamp(rawPoints[cursor].Lanes, 2, 5);
            sBridge[i] = rawPoints[cursor].Bridge;
        }

        // Heading & curvature (smoothed over 300 m window for silky VR road geometry)
        var sHeading = new float[nSamples];
        var sCurv = new float[nSamples];
        for (int i = 0; i < nSamples; i++)
        {
            int i0 = Math.Max(0, i - 1);
            int i1 = Math.Min(nSamples - 1, i + 1);
            sHeading[i] = (float)BearingRad(sLat[i0], sLon[i0], sLat[i1], sLon[i1]);
        }
        // Smooth heading lightly with circular mean over ±2 samples (400 m)
        var smoothHead = new float[nSamples];
        for (int i = 0; i < nSamples; i++)
        {
            double sx = 0, sy = 0;
            for (int k = -2; k <= 2; k++)
            {
                int j = Math.Clamp(i + k, 0, nSamples - 1);
                double w = k == 0 ? 0.35 : Math.Abs(k) == 1 ? 0.225 : 0.1;
                sx += w * Math.Cos(sHeading[j]);
                sy += w * Math.Sin(sHeading[j]);
            }
            smoothHead[i] = (float)Math.Atan2(sy, sx);
        }
        for (int i = 0; i < nSamples; i++)
        {
            int i0 = Math.Max(0, i - 1);
            int i1 = Math.Min(nSamples - 1, i + 1);
            double dh = WrapAngle(smoothHead[i1] - smoothHead[i0]);
            double ds = Math.Max(StepM, (i1 - i0) * StepM);
            sCurv[i] = (float)Math.Clamp(dh / ds, -0.0025, 0.0025);
        }

        // Sample GEDTM30 elevation + ESA WorldCover RGB across all 11 lateral offsets
        Console.WriteLine("[RouteExtractor] Sampling GEDTM30 GeoTIFF & WorldCover BC1 raster...");
        var rawElev = new double[nSamples];
        var latElev = new double[nSamples, LateralOffsets.Length];
        var latRgb = new byte[nSamples, LateralOffsets.Length * 3];

        using (var dem = new GeoTiffDemSampler(tifPath))
        using (var col = new SurroundColourSampler(colPath))
        {
            for (int i = 0; i < nSamples; i++)
            {
                double h = smoothHead[i];
                // Right perpendicular bearing = heading + pi/2
                double rightBearing = h + Math.PI * 0.5;
                for (int k = 0; k < LateralOffsets.Length; k++)
                {
                    OffsetLatLon(sLat[i], sLon[i], rightBearing, LateralOffsets[k], out double pLat, out double pLon);
                    double z = dem.Sample(pLat, pLon);
                    if (!double.IsFinite(z)) z = i > 0 ? rawElev[i - 1] : 60.0;
                    latElev[i, k] = z;
                    if (k == 5) rawElev[i] = z;

                    col.SampleRgb(pLat, pLon, out byte r, out byte g, out byte b);
                    latRgb[i, k * 3 + 0] = r;
                    latRgb[i, k * 3 + 1] = g;
                    latRgb[i, k * 3 + 2] = b;
                }
            }
        }

        // Smooth road centreline elevation (Gaussian sigma = 2.5 samples = 250 m) for comfortable VR riding
        var smoothElev = new float[nSamples];
        for (int i = 0; i < nSamples; i++)
        {
            double num = 0, den = 0;
            for (int k = -8; k <= 8; k++)
            {
                int j = Math.Clamp(i + k, 0, nSamples - 1);
                double w = Math.Exp(-0.5 * (k / 2.5) * (k / 2.5));
                num += w * rawElev[j];
                den += w;
            }
            smoothElev[i] = (float)(num / den);
        }
        // Compute grade & valley mist factor (low relative to 10 km rolling mean)
        var sGrade = new float[nSamples];
        var sValleyMist = new byte[nSamples];
        for (int i = 0; i < nSamples; i++)
        {
            int i0 = Math.Max(0, i - 1);
            int i1 = Math.Min(nSamples - 1, i + 1);
            sGrade[i] = (float)Math.Clamp((smoothElev[i1] - smoothElev[i0]) / Math.Max(StepM, (i1 - i0) * StepM), -0.045, 0.045);

            double mean10k = 0;
            int cnt = 0;
            for (int k = -50; k <= 50; k += 2)
            {
                int j = Math.Clamp(i + k, 0, nSamples - 1);
                mean10k += smoothElev[j];
                cnt++;
            }
            mean10k /= cnt;
            double dip = mean10k - smoothElev[i]; // positive in river valleys (Ouse, Trent, Don, Calder)
            sValleyMist[i] = (byte)Math.Clamp((int)Math.Round(Math.Clamp((dip + 8.0) / 48.0, 0.0, 1.0) * 255.0), 0, 255);
        }

        // Spatial index of M1 samples for fast nearest-point projection
        var grid = new Dictionary<(int, int), List<int>>();
        for (int i = 0; i < nSamples; i++)
        {
            var cell = ((int)Math.Floor(sLat[i] * 50.0), (int)Math.Floor(sLon[i] * 50.0));
            if (!grid.TryGetValue(cell, out var list)) grid[cell] = list = [];
            list.Add(i);
        }

        bool ProjectToM1(double lat, double lon, double maxDistM, out double projS, out double signedLatM, out int nearIdx)
        {
            projS = 0; signedLatM = 0; nearIdx = -1;
            int cy = (int)Math.Floor(lat * 50.0), cx = (int)Math.Floor(lon * 50.0);
            double bestD2 = maxDistM * maxDistM;
            int bestI = -1;
            for (int dy = -1; dy <= 1; dy++)
                for (int dx = -1; dx <= 1; dx++)
                {
                    if (!grid.TryGetValue((cy + dy, cx + dx), out var list)) continue;
                    foreach (int i in list)
                    {
                        double d = HaversineM(lat, lon, sLat[i], sLon[i]);
                        if (d * d < bestD2) { bestD2 = d * d; bestI = i; }
                    }
                }
            if (bestI < 0) return false;
            nearIdx = bestI;
            double h = smoothHead[bestI];
            double northM = (lat - sLat[bestI]) * 111320.0;
            double eastM = (lon - sLon[bestI]) * 111320.0 * Math.Cos(sLat[bestI] * Math.PI / 180.0);
            double fwd = northM * Math.Cos(h) + eastM * Math.Sin(h);
            double right = -northM * Math.Sin(h) + eastM * Math.Cos(h);
            projS = Math.Clamp(bestI * StepM + fwd, 0.0, totalLenM);
            signedLatM = right;
            return Math.Abs(right) <= maxDistM;
        }

        // Project woodland & urban areas onto left/right density per 100 m slice
        var woodLeft = new int[nSamples];
        var woodRight = new int[nSamples];
        var urbanGlow = new int[nSamples];
        foreach (var aw in areaWays)
        {
            if (!nodeCoords.TryGetValue(aw.Nodes[0], out var p0)) continue;
            if (!ProjectToM1(p0.Lat, p0.Lon, 900.0, out _, out double latM, out int idx)) continue;
            if (aw.Kind == "wood")
            {
                for (int k = -2; k <= 2; k++)
                {
                    int j = Math.Clamp(idx + k, 0, nSamples - 1);
                    if (latM < 0) woodLeft[j]++;
                    else woodRight[j]++;
                }
            }
            else
            {
                for (int k = -4; k <= 4; k++)
                {
                    int j = Math.Clamp(idx + k, 0, nSamples - 1);
                    urbanGlow[j]++;
                }
            }
        }

        // Project real OSM overbridges crossing M1
        var overbridges = new List<RouteOverbridge>();
        foreach (var bw in bridgeWays)
        {
            if (bw.Nodes.Length < 2) continue;
            if (!nodeCoords.TryGetValue(bw.Nodes[0], out var pa)) continue;
            if (!nodeCoords.TryGetValue(bw.Nodes[^1], out var pb)) continue;
            double midLat = 0.5 * (pa.Lat + pb.Lat), midLon = 0.5 * (pa.Lon + pb.Lon);
            if (!ProjectToM1(midLat, midLon, 180.0, out double sM, out double latM, out int idx)) continue;
            if (Math.Abs(latM) > 45.0) continue;

            // Check that bridge actually crosses the M1 axis (bearing angle difference > 25 deg)
            double bBear = BearingRad(pa.Lat, pa.Lon, pb.Lat, pb.Lon);
            double diff = Math.Abs(WrapAngle(bBear - smoothHead[idx]));
            if (diff > Math.PI * 0.5) diff = Math.PI - diff;
            if (diff < 0.35) continue; // parallel bridge, not an overbridge

            double skewDeg = (diff - Math.PI * 0.5) * 180.0 / Math.PI;
            overbridges.Add(new RouteOverbridge(sM, bw.WidthM, (float)Math.Clamp(skewDeg, -35.0, 35.0), bw.Kind, bw.Name));
        }
        // Deduplicate overbridges within 65 m (dual carriageways crossing over M1)
        overbridges.Sort((a, b) => a.SMetres.CompareTo(b.SMetres));
        var dedupBridges = new List<RouteOverbridge>();
        foreach (var ob in overbridges)
        {
            if (dedupBridges.Count > 0 && ob.SMetres - dedupBridges[^1].SMetres < 65.0)
            {
                var prev = dedupBridges[^1];
                dedupBridges[^1] = prev with { WidthM = Math.Min(28f, prev.WidthM + ob.WidthM * 0.6f) };
            }
            else dedupBridges.Add(ob);
        }

        // Project real OSM skyline features (pylons, cooling towers, chimneys, masts, turbines)
        var skyline = new List<RouteSkylineItem>();
        foreach (var sn in specialNodes)
        {
            if (sn.Kind == "junction") continue;
            double maxD = sn.Kind is "cooling_tower" or "mast" ? 2400.0 : 1100.0;
            if (!ProjectToM1(sn.Lat, sn.Lon, maxD, out double sM, out double latM, out _)) continue;
            if (Math.Abs(latM) < 42.0) continue; // keep clear of carriageway
            skyline.Add(new RouteSkylineItem(sM, (float)latM, sn.Kind, sn.HeightM));
        }
        // Cap density of pylons/turbines so skyline looks authentic & clean (keep every pylon >= 280 m apart on same side)
        skyline.Sort((a, b) => a.SMetres.CompareTo(b.SMetres));
        var cleanSkyline = new List<RouteSkylineItem>();
        foreach (var item in skyline)
        {
            if (item.Kind is "cooling_tower" or "mast") { cleanSkyline.Add(item); continue; }
            bool tooClose = false;
            for (int k = cleanSkyline.Count - 1; k >= Math.Max(0, cleanSkyline.Count - 12); k--)
            {
                var prev = cleanSkyline[k];
                if (prev.Kind == item.Kind && Math.Sign(prev.LateralM) == Math.Sign(item.LateralM)
                    && Math.Abs(prev.SMetres - item.SMetres) < 280.0)
                { tooClose = true; break; }
            }
            if (!tooClose) cleanSkyline.Add(item);
        }

        // Extract M1 junctions (J1..J48) + match nearby slip-road OSM destination tags
        var linkNear = new List<(double S, bool Nb, string Dest, string DestRef)>();
        foreach (var lw in linkWays)
        {
            if (!nodeCoords.TryGetValue(lw.Nodes[0], out var p0) || !nodeCoords.TryGetValue(lw.Nodes[^1], out var p1)) continue;
            if (!ProjectToM1(p0.Lat, p0.Lon, 120.0, out double sM, out _, out int idx)) continue;
            double b = BearingRad(p0.Lat, p0.Lon, p1.Lat, p1.Lon);
            bool nb = Math.Cos(WrapAngle(b - smoothHead[idx])) > 0;
            linkNear.Add((sM, nb, lw.Dest, lw.DestRef));
        }

        var jctByRef = new Dictionary<string, (double S, double Lat, double Lon, string Name)>();
        foreach (var sn in specialNodes.Where(x => x.Kind == "junction" && x.Ref.Length > 0))
        {
            if (!ProjectToM1(sn.Lat, sn.Lon, 120.0, out double sM, out _, out _)) continue;
            string r = sn.Ref.Trim();
            if (!jctByRef.ContainsKey(r))
                jctByRef[r] = (sM, sn.Lat, sn.Lon, sn.Name);
        }
        var junctions = new List<RouteJunction>();
        int jIdx = 0;
        foreach (var kv in jctByRef.OrderBy(x => x.Value.S))
        {
            double sM = kv.Value.S;
            var nbL = linkNear.Where(l => l.Nb && Math.Abs(l.S - sM) < 700 && (l.Dest.Length > 0 || l.DestRef.Length > 0)).FirstOrDefault();
            var sbL = linkNear.Where(l => !l.Nb && Math.Abs(l.S - sM) < 700 && (l.Dest.Length > 0 || l.DestRef.Length > 0)).FirstOrDefault();
            junctions.Add(new RouteJunction(
                jIdx++, kv.Key, kv.Value.Name, sM, kv.Value.Lat, kv.Value.Lon,
                nbL.Dest ?? "", nbL.DestRef ?? "", sbL.Dest ?? "", sbL.DestRef ?? ""));
        }

        // Canonical M1 Service Areas (real coordinates projected cleanly onto our stitched M1)
        var rawServices = new (string Name, double Lat, double Lon, string Side, bool BridgeCafe)[]
        {
            ("London Gateway Services", 51.6272, -0.2643, "west", false),
            ("Toddington Services", 51.9462, -0.5023, "both", false),
            ("Newport Pagnell Services", 52.0835, -0.7475, "both", true),
            ("Watford Gap Services", 52.3072, -1.1243, "both", false),
            ("Leicester Forest East Services", 52.6194, -1.2063, "both", true),
            ("Donington Park Services", 52.8257, -1.3075, "west", false),
            ("Trowell Services", 52.9612, -1.2692, "both", false),
            ("Tibshelf Services", 53.1338, -1.3267, "both", false),
            ("Woodall Services", 53.3177, -1.2798, "both", false),
            ("Woolley Edge Services", 53.6196, -1.5471, "both", false),
        };
        var serviceAreas = new List<RouteServiceArea>();
        foreach (var sa in rawServices)
        {
            if (ProjectToM1(sa.Lat, sa.Lon, 1500.0, out double sM, out _, out _))
                serviceAreas.Add(new RouteServiceArea(sa.Name, sM, sa.Side, sa.BridgeCafe));
        }

        // Iconic M1 Landmarks projected onto real M1 coordinates!
        var rawLandmarks = new (string Id, string Name, double Lat, double Lon, string Kind)[]
        {
            ("chiltern_chalk", "Chiltern Chalk Cuttings", 51.8840, -0.4430, "chalk_cutting"),
            ("leicester_forest_east", "Leicester Forest East Bridge Cafe", 52.6194, -1.2063, "bridge_cafe"),
            ("ratcliffe_towers", "Ratcliffe-on-Soar Power Station", 52.8665, -1.2545, "cooling_towers_8"),
            ("tinsley_viaduct", "Tinsley Viaduct", 53.4106, -1.4044, "viaduct"),
            ("emley_moor", "Emley Moor Transmitting Station", 53.6121, -1.6644, "emley_mast"),
        };
        var landmarks = new List<RouteLandmark>();
        foreach (var lm in rawLandmarks)
        {
            if (ProjectToM1(lm.Lat, lm.Lon, 9500.0, out double sM, out double latM, out _))
                landmarks.Add(new RouteLandmark(lm.Id, lm.Name, sM, (float)latM, lm.Kind));
        }

        // Write binary strip: app/environments/routes/m1_route.bin
        Directory.CreateDirectory(outDir);
        string binPath = Path.Combine(outDir, "m1_route.bin");
        using (var bw = new BinaryWriter(File.Create(binPath)))
        {
            bw.Write("M1RT"u8);          // 4B magic
            bw.Write((ushort)1);         // 2B version
            bw.Write((ushort)nSamples);  // 2B sample count
            bw.Write((float)StepM);      // 4B step metres
            bw.Write((float)totalLenM);  // 4B total length metres

            for (int i = 0; i < nSamples; i++)
            {
                bw.Write(smoothHead[i]);
                bw.Write(sCurv[i]);
                bw.Write(smoothElev[i]);
                bw.Write(sGrade[i]);

                // 11 lateral relative heights (decimetres, int16)
                for (int k = 0; k < LateralOffsets.Length; k++)
                {
                    double dh = Math.Clamp(latElev[i, k] - smoothElev[i], -90.0, 140.0);
                    bw.Write((short)Math.Round(dh * 10.0));
                }
                // 11 lateral WorldCover RGB triples
                for (int k = 0; k < LateralOffsets.Length * 3; k++)
                    bw.Write(latRgb[i, k]);

                // Per-stretch lighting & barrier variety (anchored to real OSM lit + UK geography!)
                double km = i * StepM / 1000.0;
                bool lit = sLit[i] || km < 42.0 || (km > 152 && km < 164) || (km > 186 && km < 200) || (km > 255 && km < 275) || km > 296;
                int lampStyle = 0;
                if (lit)
                {
                    // Authentic 2004 UK motorway mix: deep orange SOX on classic stretches, warm golden SON near junctions/cities
                    if (km < 22 || (km >= 152 && km < 164) || (km >= 255 && km < 275)) lampStyle = 2; // golden SON
                    else lampStyle = 1; // deep orange SOX dual-arm
                }
                // Central reservation barrier style: concrete step on urban/busy sections, classic twin Armco on rural, shrubbed median through green rolling belts
                int barrierStyle = (km < 48 || (km > 150 && km < 170) || (km > 250 && km < 280)) ? 1
                    : ((km > 85 && km < 135) || (km > 205 && km < 245)) ? 2 : 0;
                bool chalk = km >= 34.0 && km <= 52.0 && (latElev[i, 4] - smoothElev[i] > 4.0 || latElev[i, 6] - smoothElev[i] > 4.0);
                bool viaduct = sBridge[i] || (km >= 261.0 && km <= 263.5); // Tinsley Viaduct + river viaducts
                int wl = Math.Clamp(woodLeft[i], 0, 15);
                int wr = Math.Clamp(woodRight[i], 0, 15);
                // Boost woodland if WorldCover RGB looks dark forest green
                if (latRgb[i, 3 * 3 + 1] > latRgb[i, 3 * 3] + 10 && latRgb[i, 3 * 3 + 1] < 92) wl = Math.Max(wl, 7);
                if (latRgb[i, 7 * 3 + 1] > latRgb[i, 7 * 3] + 10 && latRgb[i, 7 * 3 + 1] < 92) wr = Math.Max(wr, 7);

                ushort flags = (ushort)(
                    (lit ? 1 : 0)
                    | ((lampStyle & 3) << 1)
                    | ((barrierStyle & 3) << 3)
                    | (viaduct ? 1 << 5 : 0)
                    | (chalk ? 1 << 6 : 0)
                    | (urbanGlow[i] > 2 ? 1 << 7 : 0)
                    | ((wl & 15) << 8)
                    | ((wr & 15) << 12));
                bw.Write(flags);
                bw.Write(sLanes[i]);
                bw.Write((byte)Math.Clamp(urbanGlow[i] * 18, 0, 255));
                bw.Write(sValleyMist[i]);
            }
        }

        // Write metadata JSON
        string metaPath = Path.Combine(outDir, "m1_route_meta.json");
        var meta = new
        {
            version = 1,
            route = "M1",
            step_m = StepM,
            sample_count = nSamples,
            total_length_m = totalLenM,
            lateral_offsets_m = LateralOffsets,
            junctions,
            services = serviceAreas,
            overbridges = dedupBridges,
            skyline = cleanSkyline,
            landmarks,
        };
        File.WriteAllText(metaPath, JsonSerializer.Serialize(meta, new JsonSerializerOptions { WriteIndented = true }));

        Console.WriteLine($"[RouteExtractor] Wrote {binPath} ({new FileInfo(binPath).Length:N0} bytes)");
        Console.WriteLine($"[RouteExtractor] Wrote {metaPath} ({new FileInfo(metaPath).Length:N0} bytes)");
        Console.WriteLine($"[RouteExtractor] Summary: {junctions.Count} junctions, {serviceAreas.Count} services, {dedupBridges.Count} overbridges, {cleanSkyline.Count} skyline features, {landmarks.Count} landmarks.");
        foreach (var j in junctions)
            Console.WriteLine($"  J{j.Ref,-4} @ {j.SMetres / 1000.0,6:F1} km  ({j.Lat:F3},{j.Lon:F3})  NB=[{j.NbExitRef} | {j.NbExitDest}]  SB=[{j.SbExitRef} | {j.SbExitDest}]");
        foreach (var lm in landmarks)
            Console.WriteLine($"  Landmark {lm.Id,-24} @ {lm.SMetres / 1000.0,6:F1} km  lat={lm.LateralM,7:F0}m");
    }

    private sealed record StitchedVertex(double Lat, double Lon, bool Lit, int Lanes, bool Bridge);

    private static List<StitchedVertex> StitchM1Northbound(List<M1WayInfo> ways, Dictionary<long, (double Lat, double Lon)> coords)
    {
        // Build directed edges for ways whose endpoints have coords
        var edgesByStart = new Dictionary<long, List<M1WayInfo>>();
        var validWays = new List<M1WayInfo>();
        foreach (var w in ways)
        {
            if (w.Nodes.Length < 2) continue;
            if (!coords.ContainsKey(w.Nodes[0]) || !coords.ContainsKey(w.Nodes[^1])) continue;
            validWays.Add(w);
            if (!edgesByStart.TryGetValue(w.Nodes[0], out var list)) edgesByStart[w.Nodes[0]] = list = [];
            list.Add(w);
        }

        // Find starting M1 northbound way nearest J1 Staples Corner (51.568, -0.228) that heads northward
        M1WayInfo? startWay = null;
        double bestScore = double.PositiveInfinity;
        foreach (var w in validWays)
        {
            var p0 = coords[w.Nodes[0]];
            var p1 = coords[w.Nodes[^1]];
            if (p1.Lat <= p0.Lat) continue; // must head north!
            double d = HaversineM(p0.Lat, p0.Lon, 51.568, -0.228);
            if (d < bestScore) { bestScore = d; startWay = w; }
        }
        if (startWay is null) throw new InvalidOperationException("Could not find M1 J1 northbound start way.");

        var used = new HashSet<long>();
        var result = new List<StitchedVertex>();
        var cur = startWay;
        double curHeading = BearingRad(coords[cur.Nodes[0]].Lat, coords[cur.Nodes[0]].Lon, coords[cur.Nodes[^1]].Lat, coords[cur.Nodes[^1]].Lon);

        while (cur is not null)
        {
            used.Add(cur.Id);
            int startIdx = result.Count == 0 ? 0 : 1;
            for (int i = startIdx; i < cur.Nodes.Length; i++)
            {
                if (coords.TryGetValue(cur.Nodes[i], out var pt))
                    result.Add(new StitchedVertex(pt.Lat, pt.Lon, cur.Lit, cur.Lanes, cur.Bridge));
            }
            var endPt = coords[cur.Nodes[^1]];
            var prevPt = coords[cur.Nodes[Math.Max(0, cur.Nodes.Length - 2)]];
            curHeading = BearingRad(prevPt.Lat, prevPt.Lon, endPt.Lat, endPt.Lon);

            // Exact connected outgoing way?
            M1WayInfo? next = null;
            if (edgesByStart.TryGetValue(cur.Nodes[^1], out var outs))
            {
                double bestDot = -2.0;
                foreach (var cand in outs)
                {
                    if (used.Contains(cand.Id)) continue;
                    var c0 = coords[cand.Nodes[0]];
                    var c1 = coords[cand.Nodes[Math.Min(1, cand.Nodes.Length - 1)]];
                    double cb = BearingRad(c0.Lat, c0.Lon, c1.Lat, c1.Lon);
                    double dot = Math.Cos(WrapAngle(cb - curHeading));
                    if (dot > bestDot) { bestDot = dot; next = cand; }
                }
            }
            // Fallback: nearest unused northbound way within 1200 m ahead
            if (next is null)
            {
                double bestD = 1200.0;
                foreach (var cand in validWays)
                {
                    if (used.Contains(cand.Id)) continue;
                    var c0 = coords[cand.Nodes[0]];
                    var c1 = coords[cand.Nodes[^1]];
                    if (c1.Lat < c0.Lat - 0.002) continue; // avoid southbound carriageway
                    if (c0.Lat < endPt.Lat - 0.004) continue; // avoid jumping backwards
                    double d = HaversineM(endPt.Lat, endPt.Lon, c0.Lat, c0.Lon);
                    if (d >= bestD) continue;
                    double cb = BearingRad(c0.Lat, c0.Lon, c1.Lat, c1.Lon);
                    if (Math.Cos(WrapAngle(cb - curHeading)) < 0.25) continue;
                    bestD = d;
                    next = cand;
                }
            }
            cur = next;
        }
        return result;
    }

    private static bool IsM1Ref(string r)
    {
        if (string.IsNullOrWhiteSpace(r)) return false;
        foreach (string tok in r.Split([';', '/', ','], StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries))
            if (tok.Equals("M1", StringComparison.OrdinalIgnoreCase)) return true;
        return false;
    }

    private static int ParseInt(string s, int fallback) =>
        int.TryParse(s.Split(';')[0].Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out int v) ? v : fallback;

    private static float ParseHeight(string s, float fallback)
    {
        s = s.Replace("m", "", StringComparison.OrdinalIgnoreCase).Trim();
        return float.TryParse(s, NumberStyles.Float, CultureInfo.InvariantCulture, out float v) && v > 0 ? v : fallback;
    }

    private static double HaversineM(double lat1, double lon1, double lat2, double lon2)
    {
        const double R = 6371000.0;
        double dLat = (lat2 - lat1) * Math.PI / 180.0;
        double dLon = (lon2 - lon1) * Math.PI / 180.0;
        double a = Math.Sin(dLat * 0.5) * Math.Sin(dLat * 0.5)
                 + Math.Cos(lat1 * Math.PI / 180.0) * Math.Cos(lat2 * Math.PI / 180.0) * Math.Sin(dLon * 0.5) * Math.Sin(dLon * 0.5);
        return 2.0 * R * Math.Atan2(Math.Sqrt(a), Math.Sqrt(Math.Max(0.0, 1.0 - a)));
    }

    private static double BearingRad(double lat1, double lon1, double lat2, double lon2)
    {
        double dy = (lat2 - lat1) * 111320.0;
        double dx = (lon2 - lon1) * 111320.0 * Math.Cos(0.5 * (lat1 + lat2) * Math.PI / 180.0);
        return Math.Atan2(dx, dy); // 0 = North, +pi/2 = East
    }

    private static void OffsetLatLon(double lat, double lon, double bearingRad, double distM, out double outLat, out double outLon)
    {
        double northM = distM * Math.Cos(bearingRad);
        double eastM = distM * Math.Sin(bearingRad);
        outLat = lat + northM / 111320.0;
        outLon = lon + eastM / (111320.0 * Math.Cos(lat * Math.PI / 180.0));
    }

    private static double WrapAngle(double a)
    {
        while (a > Math.PI) a -= 2.0 * Math.PI;
        while (a < -Math.PI) a += 2.0 * Math.PI;
        return a;
    }

    private sealed class GeoTiffDemSampler : IDisposable
    {
        private readonly Tiff _tiff;
        private readonly int _width, _height, _tileW, _tileH;
        private readonly double _originLon, _originLat, _pxLon, _pxLat;
        private readonly Dictionary<(int, int), float[]> _cache = new();
        private readonly byte[] _tileBuf;

        public GeoTiffDemSampler(string path)
        {
            Tiff.SetErrorHandler(new SilentTiffErrorHandler());
            _tiff = Tiff.Open(path, "r") ?? throw new InvalidOperationException($"Cannot open GeoTIFF {path}");
            _width = _tiff.GetField(TiffTag.IMAGEWIDTH)[0].ToInt();
            _height = _tiff.GetField(TiffTag.IMAGELENGTH)[0].ToInt();
            _tileW = _tiff.GetField(TiffTag.TILEWIDTH)[0].ToInt();
            _tileH = _tiff.GetField(TiffTag.TILELENGTH)[0].ToInt();
            var scaleField = _tiff.GetField((TiffTag)33550);
            var tieField = _tiff.GetField((TiffTag)33922);
            double[] scale = scaleField[1].ToDoubleArray();
            double[] tie = tieField[1].ToDoubleArray();
            _pxLon = scale[0];
            _pxLat = scale[1];
            _originLon = tie[3];
            _originLat = tie[4];
            _tileBuf = new byte[_tileW * _tileH * 4];
            Console.WriteLine($"[GeoTiffDemSampler] {_width}x{_height}, tile {_tileW}x{_tileH}, origin ({_originLon:F5},{_originLat:F5}), px ({_pxLon:G6},{_pxLat:G6})");
        }

        public double Sample(double lat, double lon)
        {
            double fx = (lon - _originLon) / _pxLon - 0.5;
            double fy = (_originLat - lat) / _pxLat - 0.5;
            int x0 = Math.Clamp((int)Math.Floor(fx), 0, _width - 2);
            int y0 = Math.Clamp((int)Math.Floor(fy), 0, _height - 2);
            double tx = Math.Clamp(fx - x0, 0.0, 1.0);
            double ty = Math.Clamp(fy - y0, 0.0, 1.0);
            double z00 = Pixel(x0, y0), z10 = Pixel(x0 + 1, y0), z01 = Pixel(x0, y0 + 1), z11 = Pixel(x0 + 1, y0 + 1);
            if (!double.IsFinite(z00) || !double.IsFinite(z10) || !double.IsFinite(z01) || !double.IsFinite(z11))
                return double.IsFinite(z00) ? z00 : double.NaN;
            return (z00 * (1 - tx) + z10 * tx) * (1 - ty) + (z01 * (1 - tx) + z11 * tx) * ty;
        }

        private float Pixel(int x, int y)
        {
            int tx = x / _tileW, ty = y / _tileH;
            if (!_cache.TryGetValue((tx, ty), out var tile))
            {
                _tiff.ReadTile(_tileBuf, 0, tx * _tileW, ty * _tileH, 0, 0);
                tile = new float[_tileW * _tileH];
                Buffer.BlockCopy(_tileBuf, 0, tile, 0, _tileBuf.Length);
                _cache[(tx, ty)] = tile;
            }
            return tile[(y % _tileH) * _tileW + (x % _tileW)];
        }

        public void Dispose() => _tiff.Dispose();

        private sealed class SilentTiffErrorHandler : TiffErrorHandler
        {
            public override void WarningHandler(Tiff tif, string method, string format, params object[] args) { }
            public override void WarningHandlerExt(Tiff tif, object clientData, string method, string format, params object[] args) { }
        }
    }

    private sealed class SurroundColourSampler : IDisposable
    {
        private readonly FileStream _fs;
        private readonly int _width, _height;
        private readonly double _originLon, _originLat, _pxLon, _pxLat;
        private readonly float _exposure;
        private readonly byte[] _block = new byte[8];

        public SurroundColourSampler(string path)
        {
            _fs = File.OpenRead(path);
            using var br = new BinaryReader(_fs, Encoding.UTF8, leaveOpen: true);
            byte[] magic = br.ReadBytes(8);
            if (!magic.AsSpan().SequenceEqual("ATLASCLR"u8)) throw new InvalidDataException("Bad ATLASCLR magic");
            int ver = br.ReadInt32();
            _width = br.ReadInt32();
            _height = br.ReadInt32();
            _ = br.ReadInt32(); // levelCount
            _originLon = br.ReadDouble();
            _originLat = br.ReadDouble();
            _pxLon = br.ReadDouble();
            _pxLat = br.ReadDouble();
            _exposure = br.ReadSingle();
            _ = br.ReadInt32();
            Console.WriteLine($"[SurroundColourSampler] {_width}x{_height}, origin ({_originLon:F5},{_originLat:F5}), exposure={_exposure:F2}");
        }

        public void SampleRgb(double lat, double lon, out byte r, out byte g, out byte b)
        {
            int x = Math.Clamp((int)((lon - _originLon) / _pxLon), 0, _width - 1);
            int y = Math.Clamp((int)((_originLat - lat) / _pxLat), 0, _height - 1);
            long blockIdx = (long)(y / 4) * (_width / 4) + (x / 4);
            _fs.Seek(64L + blockIdx * 8L, SeekOrigin.Begin);
            _fs.ReadExactly(_block);
            ushort c0 = BinaryPrimitives.ReadUInt16LittleEndian(_block);
            ushort c1 = BinaryPrimitives.ReadUInt16LittleEndian(_block.AsSpan(2));
            Span<byte> pal = stackalloc byte[12];
            Expand565(c0, pal);
            Expand565(c1, pal[3..]);
            for (int c = 0; c < 3; c++)
            {
                int a = pal[c], b2 = pal[3 + c];
                pal[6 + c] = (byte)(c0 > c1 ? (2 * a + b2) / 3 : (a + b2) / 2);
                pal[9 + c] = (byte)(c0 > c1 ? (a + 2 * b2) / 3 : 0);
            }
            uint indices = BinaryPrimitives.ReadUInt32LittleEndian(_block.AsSpan(4));
            int idx = (int)((indices >> (2 * (4 * (y % 4) + (x % 4)))) & 3u);
            r = pal[idx * 3 + 0];
            g = pal[idx * 3 + 1];
            b = pal[idx * 3 + 2];
        }

        private static void Expand565(ushort value, Span<byte> rgb)
        {
            int r = (value >> 11) & 31, g = (value >> 5) & 63, b = value & 31;
            rgb[0] = (byte)((r << 3) | (r >> 2));
            rgb[1] = (byte)((g << 2) | (g >> 4));
            rgb[2] = (byte)((b << 3) | (b >> 2));
        }

        public void Dispose() => _fs.Dispose();
    }
}
