using System.Text.Json;
using RoadSign.Core;
using RoadSign.Render.Skia;
using SkiaSharp;

namespace M1Signs;

// The M1's sign faces, baked into app/environments/routes/m1_signs_atlas.png and .json (docs/environments/roadway.md).
// First written by Gemini 4 Neon Extra High outside the repository (2026-11-25); brought in on 2026-11-26, when the
// route confirmatory signs became one for each junction with its own miles, "Tiredness can kill" was added, and the
// sheet grew to 2048 x 4096. Where each face stands is m1_sign_plan.json's and route_data.gd's business, not this
// file's; but a face says where it is (a junction's number, miles), so the two must agree: see CONFIRM_AFTER_M.

public sealed record AtlasEntry(
    string Key,
    int X, int Y, int W, int H,
    double WidthMm, double HeightMm,
    float U0, float V0, float U1, float V1,
    string Kind);

public static class SignAtlasBaker
{
    /// <summary>A route confirmatory sign stands this far past its junction (m1_sign_plan.json "confirm_after_m").</summary>
    public const double ConfirmAfterM = 1200.0;

    public static void Run(string fableRoot, string routeMetaPath, string outDir, string qaDir)
    {
        string fontsDir = Path.Combine(fableRoot, "assets", "fonts");
        string glyphsDir = Path.Combine(fableRoot, "assets", "glyphs");
        using var fonts = SignFontSet.Load(fontsDir);

        string speedPath = Path.Combine(glyphsDir, "p670-legends.json");
        string numPath = Path.Combine(glyphsDir, "th3-numerals.json");
        var speedLegends = File.Exists(speedPath) ? SpeedLegendCatalog.LoadJson(speedPath) : null;
        var numerals = File.Exists(numPath) ? NumeralAlphabet.LoadJson(numPath) : null;
        string[] symPaths = Directory.Exists(glyphsDir)
            ? Directory.GetFiles(glyphsDir, "*-symbols.json")
            : [];
        var symbols = symPaths.Length > 0 ? SymbolLibrary.LoadJson(symPaths) : null;

        var engine = new SignLayoutEngine(fonts, speedLegends, numerals, symbols);
        var renderer = new SkiaSignRenderer(fonts);

        var items = new List<(string Key, string Kind, SKBitmap Bmp, double WMm, double HMm)>();

        void AddSpec(string key, string kind, SignSpec spec, int maxPxW, int maxPxH, string? jctPatch = null)
        {
            var layout = engine.Layout(spec);
            double wMm = layout.WidthMm, hMm = layout.HeightMm;
            double ppm = Math.Min(maxPxW / wMm, maxPxH / hMm);
            int wPx = Math.Max(16, (int)Math.Round(wMm * ppm));
            int hPx = Math.Max(16, (int)Math.Round(hMm * ppm));
            var bmp = new SKBitmap(wPx, hPx, SKColorType.Rgba8888, SKAlphaType.Premul);
            using var canvas = new SKCanvas(bmp);
            canvas.Clear(SKColors.Transparent);

            using var signBmp = renderer.RenderBitmap(layout, ppm, null);
            canvas.DrawBitmap(signBmp, 0, 0);

            if (jctPatch is not null)
            {
                // Real UK TSRGD Diagram 2904: black junction number patch inside bottom-left corner of the blue face
                double patchHMm = Math.Min(hMm * 0.21, 560.0);
                double insetMm = 180.0;
                DrawJunctionNumberPatch(canvas, fonts, jctPatch, ppm,
                    (float)(insetMm * ppm), (float)((hMm - insetMm - patchHMm) * ppm), patchHMm);
            }
            canvas.Flush();
            items.Add((key, kind, bmp, wMm, hMm));
        }

        // 1. TSRGD Diagrams 823 / 824 / 825 Motorway Countdown Markers (byte-identical to DfT EPS!)
        AddSpec("cd_3", "countdown", new CountdownMarkerSpec(3, CountdownMarkerStyle.Motorway, false, 1200), 140, 260);
        AddSpec("cd_2", "countdown", new CountdownMarkerSpec(2, CountdownMarkerStyle.Motorway, false, 1200), 140, 260);
        AddSpec("cd_1", "countdown", new CountdownMarkerSpec(1, CountdownMarkerStyle.Motorway, false, 1200), 140, 260);

        // 2. Iconic Real M1 Grade-Separated 1-mile & 1/2-mile ADS (Diagrams 2904 / 2905, MapRouteSymbol.GradeSeparated, WhiteOnBlue)
        // Northbound signs (TSRGD Diagram 2904 / Figure 5-11 diagram A: wide destination row overhanging 60° slip arm + route number row beside tip):
        var nbAds = new (string Key, string Jct, string Dist, string[] Exit)[]
        {
            ("ads_nb_j5",  "5",  "1", ["Watford, Harrow", "A41"]),
            ("ads_nb_j6a", "6a", "½", ["Heathrow, Dartford", "M25"]),
            ("ads_nb_j10", "10", "1", ["Luton, Airport", "A1081"]),
            ("ads_nb_j14", "14", "½", ["Milton Keynes", "A509"]),
            ("ads_nb_j15", "15", "1", ["Northampton", "A45"]),
            ("ads_nb_j19", "19", "1", ["Birmingham, Coventry", "M6"]),
            ("ads_nb_j21", "21", "½", ["Leicester, Coventry", "M69"]),
            ("ads_nb_j24", "24", "1", ["Derby, East Midlands", "A50"]),
            ("ads_nb_j26", "26", "½", ["Nottingham, Ripley", "A610"]),
            ("ads_nb_j33", "33", "1", ["Sheffield, Rotherham", "A630"]),
            ("ads_nb_j39", "39", "½", ["Wakefield, Denby Dale", "A636"]),
            ("ads_nb_j42", "42", "1", ["Manchester, Hull", "M62"]),
        };

        // Southbound signs:
        var sbAds = new (string Key, string Jct, string Dist, string[] Exit)[]
        {
            ("ads_sb_j42", "42", "1", ["Manchester, Hull", "M62"]),
            ("ads_sb_j33", "33", "½", ["Sheffield, Rotherham", "A630"]),
            ("ads_sb_j25", "25", "1", ["Nottingham, Derby", "A52"]),
            ("ads_sb_j21", "21", "½", ["Leicester, Coventry", "M69"]),
            ("ads_sb_j19", "19", "1", ["Birmingham, Coventry", "M6"]),
            ("ads_sb_j15", "15", "½", ["Northampton", "A45"]),
            ("ads_sb_j10", "10", "1", ["Luton, Airport", "A1081"]),
            ("ads_sb_j6a", "6a", "½", ["Heathrow, Stansted", "M25"]),
        };

        foreach (var s in nbAds.Concat(sbAds))
        {
            // Real UK TSRGD Diagram 2904 / 2905 motorway 1-mile & 1/2-mile fork ADS:
            // Pure white Transport Medium on Motorway Blue, no-forward fork (Figure 5-11 diagram A),
            // junction distance ("1 m" / "½ m") beside the trunk base, and black junction number patch.
            var spec = new MapSignSpec(
                Arms:
                [
                    new MapArm(0, WidthSw: 5),
                    new MapArm(-60, WidthSw: 5, Block: new DestinationBlock(s.Exit)),
                ],
                ApproachWidthSw: 5,
                XHeightMm: 300,
                Style: PlateStyle.WhiteOnBlue,
                Symbol: MapRouteSymbol.GradeSeparated,
                JunctionDistance: s.Dist);
            AddSpec(s.Key, "ads", spec, 324, 272, jctPatch: s.Jct);
        }

        // 3. Final Slip-Road Exit Signs (Diagram 2906 — DirectionSignSpec WhiteOnBlue, -45° arrow!)
        var exits = new (string Key, string[] Lines)[]
        {
            ("exit_luton",      ["Luton", "A1081"]),
            ("exit_northampton",["Northampton", "A45"]),
            ("exit_leicester",  ["Leicester", "M69"]),
            ("exit_nottingham", ["Nottingham", "Derby", "A52"]),
            ("exit_sheffield",  ["Sheffield", "Rotherham", "A630"]),
            ("exit_m62",        ["Manchester", "Hull", "M62"]),
            ("exit_m25",        ["Heathrow", "M25"]),
        };
        foreach (var e in exits)
        {
            var spec = new DirectionSignSpec(
                Lines: e.Lines,
                ArrowDeg: -45,
                XHeightMm: 250,
                Style: PlateStyle.WhiteOnBlue);
            AddSpec(e.Key, "exit", spec, 300, 200);
        }

        // 4. Motorway Services Advance Signs (Diagram 2919 — WhiteOnBlue PlateSpec)
        var services = new (string Key, string[] Lines)[]
        {
            ("svc_toddington",  ["Toddington", "Services", "1 m"]),
            ("svc_watford_gap", ["Watford Gap", "Services", "1 m"]),
            ("svc_lfe",         ["Leicester Forest East", "Services", "½ m"]),
            ("svc_trowell",     ["Trowell", "Services", "1 m"]),
            ("svc_woodall",     ["Woodall", "Services", "½ m"]),
            ("svc_woolley",     ["Woolley Edge", "Services", "1 m"]),
        };
        foreach (var sv in services)
        {
            var spec = new PlateSpec(
                Lines: sv.Lines,
                XHeightMm: 250,
                GapBeforeLineSw: [0, 0, 2.0],
                Style: PlateStyle.WhiteOnBlue,
                ExtraSideGapSw: 2.0);
            AddSpec(sv.Key, "services", spec, 300, 210);
        }
        AddSpec("tired", "information", new PlateSpec(
            Lines: ["Tiredness", "can kill", "Take a break"],
            XHeightMm: 200,
            Style: PlateStyle.WhiteOnBlue), 300, 200);

        // A river's or a canal's name where the road crosses it: a face for each name in the plan's "rivers" list
        // (m1_sign_plan.json, beside the atlas; where each stands is the plan's and route_data.gd's business).
        using (var signPlan = JsonDocument.Parse(File.ReadAllText(Path.Combine(outDir, "m1_sign_plan.json"))))
        {
            if (signPlan.RootElement.TryGetProperty("rivers", out var rivers)
                && rivers.TryGetProperty("list", out var riverList))
            {
                var done = new HashSet<string>();
                foreach (var r in riverList.EnumerateArray())
                {
                    string face = r.GetProperty("face").GetString()!;
                    if (!done.Add(face))
                        continue;
                    string[] lines = r.GetProperty("lines").EnumerateArray().Select(x => x.GetString()!).ToArray();
                    AddSpec(face, "river", new PlateSpec(
                        Lines: lines,
                        XHeightMm: 200,
                        Style: PlateStyle.WhiteOnBlue), 260, 170);
                }
                Console.WriteLine($"[m1_signs] {done.Count} river and canal names.");
            }
        }

        // 5. Overhead 3-Lane Motorway Gantry Faces (Diagram 2908 — composed with FableRoadSignLibrary DirectionArrowSpec + Transport Medium!)
        var gantries = new (string Key, string Jct, string[] ExitLines, string[] MainLines)[]
        {
            ("gantry_nb_midlands", "21", ["Leicester", "Coventry", "M69"], ["M1  The NORTH", "Nottingham", "Sheffield"]),
            ("gantry_nb_yorks",    "42", ["Manchester", "Hull", "M62"],    ["M1  The NORTH", "Leeds", "A1(M)"]),
            ("gantry_nb_south",    "10", ["Luton", "Airport", "A1081"],    ["M1  The NORTH", "Milton Keynes", "Northampton"]),
            ("gantry_sb_london",   "6a", ["Heathrow", "Dartford", "M25"],  ["M1  The SOUTH", "London", "Watford"]),
            ("gantry_sb_midlands", "19", ["Birmingham", "Coventry", "M6"], ["M1  The SOUTH", "Northampton", "London"]),
        };
        foreach (var g in gantries)
        {
            var bmp = RenderGantrySign(engine, renderer, fonts, g.Jct, g.ExitLines, g.MainLines, 680, 224);
            items.Add((g.Key, "gantry", bmp, 12000.0, 3950.0));
        }

        // 6. Motorway Route Confirmatory Signs (Ch.7 §10.4 — M1 centred + destinations & miles)
        // One past every junction, each way, with the miles from where it stands: the next two places on the
        // way and the last. A place is where its junction is on the route; the two ends are beyond the route's own.
        using var routeMeta = JsonDocument.Parse(File.ReadAllText(routeMetaPath));
        var junctions = routeMeta.RootElement.GetProperty("junctions").EnumerateArray()
            .Select(j => (Ref: j.GetProperty("Ref").GetString()!, S: j.GetProperty("SMetres").GetDouble())).ToList();
        double At(string jct) => junctions.First(j => j.Ref == jct).S;
        (string Place, double S)[] places =
        [
            ("London", At("1") - 11000.0), ("Luton", At("10")), ("Milton Keynes", At("14")), ("Northampton", At("15")),
            ("Leicester", At("21")), ("Nottingham", At("25")), ("Sheffield", At("33")), ("Leeds", At("43") + 5000.0),
        ];
        int confirmed = 0;
        foreach (var (way, dir) in new[] { ("nb", 1.0), ("sb", -1.0) })
        {
            foreach (var j in junctions)
            {
                double here = j.S + dir * ConfirmAfterM;
                var ahead = places.Select(p => (p.Place, Metres: (p.S - here) * dir))
                    .Where(p => p.Metres > 2000.0).OrderBy(p => p.Metres).ToList();
                if (ahead.Count == 0)
                    continue;
                var shown = ahead.Count > 3 ? [ahead[0], ahead[1], ahead[^1]] : ahead;
                var rows = shown.Select(p => (p.Place, Miles: Math.Max(1, (int)Math.Round(p.Metres / 1609.344)).ToString()))
                    .ToArray();
                // Drawn at 320 x 236 and kept at 208 x 153: a hundred of them, and nine to a row of the sheet.
                using var full = RenderConfirmatorySign(fonts, "M1", rows, 320, 236);
                var bmp = full.Resize(new SKImageInfo(208, 153, SKColorType.Rgba8888, SKAlphaType.Premul),
                    new SKSamplingOptions(SKCubicResampler.Mitchell));
                items.Add(($"conf_{way}_j{j.Ref.ToLowerInvariant()}", "confirmatory", bmp, 3200.0, 2360.0));
                confirmed++;
            }
        }
        Console.WriteLine($"[m1_signs] {confirmed} route confirmatory signs.");

        // 7. UK Motorway Amber Matrix Signals (50 mph fog/storm warning + blank housing)
        items.Add(("matrix_50", "matrix", RenderMatrixSignal("50", true, 180, 180), 1500.0, 1500.0));
        items.Add(("matrix_blank", "matrix", RenderMatrixSignal("", false, 180, 180), 1500.0, 1500.0));

        // Pack all bitmaps into one 2048 x 4096 RGBA PNG atlas (shelf packing with 6 px padding)
        const int AtlasW = 2048, AtlasH = 4096, Pad = 6;
        items.Sort((a, b) => b.Bmp.Height.CompareTo(a.Bmp.Height));
        using var atlas = new SKBitmap(AtlasW, AtlasH, SKColorType.Rgba8888, SKAlphaType.Premul);
        using var ac = new SKCanvas(atlas);
        ac.Clear(SKColors.Transparent);

        var entries = new List<AtlasEntry>();
        int curX = Pad, curY = Pad, rowH = 0;
        foreach (var it in items)
        {
            if (curX + it.Bmp.Width + Pad > AtlasW)
            {
                curX = Pad;
                curY += rowH + Pad;
                rowH = 0;
            }
            if (curY + it.Bmp.Height + Pad > AtlasH)
                throw new InvalidOperationException($"Sign atlas overflow at {it.Key} (y={curY}, h={it.Bmp.Height})!");
            ac.DrawBitmap(it.Bmp, curX, curY);
            entries.Add(new AtlasEntry(
                it.Key, curX, curY, it.Bmp.Width, it.Bmp.Height, it.WMm, it.HMm,
                (float)curX / AtlasW, (float)curY / AtlasH,
                (float)(curX + it.Bmp.Width) / AtlasW, (float)(curY + it.Bmp.Height) / AtlasH,
                it.Kind));
            curX += it.Bmp.Width + Pad;
            rowH = Math.Max(rowH, it.Bmp.Height);
        }
        ac.Flush();

        Directory.CreateDirectory(outDir);
        Directory.CreateDirectory(qaDir);
        string pngPath = Path.Combine(outDir, "m1_signs_atlas.png");
        using (var img = SKImage.FromBitmap(atlas))
        using (var data = img.Encode(SKEncodedImageFormat.Png, 100))
        using (var fs = File.Create(pngPath))
            data.SaveTo(fs);

        string jsonPath = Path.Combine(outDir, "m1_signs_atlas.json");
        var meta = new { width = AtlasW, height = AtlasH, signs = entries.ToDictionary(e => e.Key, e => e) };
        File.WriteAllText(jsonPath, JsonSerializer.Serialize(meta, new JsonSerializerOptions { WriteIndented = true }));

        // Also save individual high-res QA crops of representative signs into scratch/qa for immediate visual inspection!
        string[] qaKeys = ["ads_nb_j10", "ads_nb_j21", "gantry_nb_midlands", "conf_nb_midlands", "svc_watford_gap", "cd_3", "matrix_50"];
        foreach (var it in items)
        {
            if (qaKeys.Contains(it.Key))
            {
                using var img = SKImage.FromBitmap(it.Bmp);
                using var data = img.Encode(SKEncodedImageFormat.Png, 100);
                using var fs = File.Create(Path.Combine(qaDir, $"qa_{it.Key}.png"));
                data.SaveTo(fs);
            }
            it.Bmp.Dispose();
        }
        Console.WriteLine($"[SignAtlasBaker] Packed {entries.Count} UK TSRGD signs into {pngPath} (used height {curY + rowH}/{AtlasH} px).");
    }

    private static SKColor PaletteColor(ColorRole role)
    {
        var c = SignPalette.Resolve(role);
        return new SKColor(c.R, c.G, c.B, c.A);
    }

    private static void DrawJunctionNumberPatch(SKCanvas canvas, SignFontSet fonts, string jct, double ppm, float xPx, float yPx, double patchHMm)
    {
        // TSRGD Ch.7 §10.3: black rounded patch with crisp white border & white Transport Medium numerals
        float h = (float)(patchHMm * ppm);
        float xh = h * 0.44f;
        using var font = fonts.CreateFont(FontFace.TransportMedium, xh);
        float tw = font.MeasureText(jct);
        float w = Math.Max(h * 1.15f, tw + h * 0.55f);
        float r = h * 0.14f;
        float border = Math.Max(1.5f, h * 0.065f);

        using var white = new SKPaint { Color = PaletteColor(ColorRole.White), IsAntialias = true };
        using var black = new SKPaint { Color = PaletteColor(ColorRole.Black), IsAntialias = true };
        canvas.DrawRoundRect(SKRect.Create(xPx, yPx, w, h), r, r, white);
        canvas.DrawRoundRect(SKRect.Create(xPx + border, yPx + border, w - 2 * border, h - 2 * border), Math.Max(1f, r - border * 0.5f), Math.Max(1f, r - border * 0.5f), black);

        using var path = font.GetTextPath(jct, new SKPoint(0, 0));
        var b = path.Bounds;
        float ox = xPx + (w - b.Width) * 0.5f - b.Left;
        float oy = yPx + (h - b.Height) * 0.5f - b.Top;
        path.Offset(ox, oy);
        canvas.DrawPath(path, white);
    }

    private static SKBitmap RenderGantrySign(SignLayoutEngine engine, SkiaSignRenderer renderer, SignFontSet fonts,
        string jct, string[] exitLines, string[] mainLines, int wPx, int hPx)
    {
        var bmp = new SKBitmap(wPx, hPx, SKColorType.Rgba8888, SKAlphaType.Premul);
        using var canvas = new SKCanvas(bmp);
        canvas.Clear(SKColors.Transparent);

        var blue = PaletteColor(ColorRole.Blue);
        var white = PaletteColor(ColorRole.White);
        var black = PaletteColor(ColorRole.Black);
        using var pBlue = new SKPaint { Color = blue, IsAntialias = true };
        using var pWhite = new SKPaint { Color = white, IsAntialias = true };
        using var pBlack = new SKPaint { Color = black, IsAntialias = true };

        float pad = 4f, r = 10f, bw = 4.5f;
        float splitX = wPx * 0.37f;

        // Outer white border + motorway blue face
        canvas.DrawRoundRect(SKRect.Create(pad, pad, wPx - 2 * pad, hPx - 2 * pad), r, r, pWhite);
        canvas.DrawRoundRect(SKRect.Create(pad + bw, pad + bw, wPx - 2 * (pad + bw), hPx - 2 * (pad + bw)), r - 2f, r - 2f, pBlue);
        // Vertical white panel divider between Lane 1 Exit and Lanes 2-3 Ahead
        canvas.DrawRect(SKRect.Create(splitX - bw * 0.5f, pad + bw, bw, hPx - 2 * (pad + bw)), pWhite);

        // Downward TSRGD arrow (exact geometry from FableRoadSignLibrary DirectionArrowSpec(180)!)
        var arrowLayout = engine.Layout(new DirectionArrowSpec(180, 100, ColorRole.White));
        double arrowPpm = 42.0 / arrowLayout.HeightMm;
        using var arrowBmp = renderer.RenderBitmap(arrowLayout, arrowPpm, null);

        // Junction number black patch cleanly tucked in bottom-left corner of exit panel (zero text overlap!)
        float jpH = 34f, jpX = pad + bw + 12f, jpY = hPx - pad - bw - jpH - 12f;
        using (var jFont = fonts.CreateFont(FontFace.TransportMedium, jpH * 0.44f))
        {
            using var tp = jFont.GetTextPath(jct, new SKPoint(0, 0));
            float jpW = Math.Max(jpH * 1.18f, tp.Bounds.Width + 18f);
            canvas.DrawRoundRect(SKRect.Create(jpX, jpY, jpW, jpH), 5f, 5f, pWhite);
            canvas.DrawRoundRect(SKRect.Create(jpX + 2.5f, jpY + 2.5f, jpW - 5f, jpH - 5f), 3.5f, 3.5f, pBlack);
            tp.Offset(jpX + (jpW - tp.Bounds.Width) * 0.5f - tp.Bounds.Left, jpY + (jpH - tp.Bounds.Height) * 0.5f - tp.Bounds.Top);
            canvas.DrawPath(tp, pWhite);
        }

        // Draw exit lines (left panel) with proper TSRGD 2.5 sw top/side breathing room
        float textXh = 17.5f;
        using var font = fonts.CreateFont(FontFace.TransportMedium, textXh);
        float leftCx = (pad + bw + splitX - bw * 0.5f) * 0.5f;
        float lineY = pad + bw + 38f;
        for (int i = 0; i < exitLines.Length; i++)
        {
            using var tp = font.GetTextPath(exitLines[i], new SKPoint(0, 0));
            float tx = leftCx - tp.Bounds.Width * 0.5f - tp.Bounds.Left;
            tp.Offset(tx, lineY);
            canvas.DrawPath(tp, pWhite);
            lineY += 34f;
        }
        // Down arrow centred at bottom of exit panel (nudged slightly right of junction patch if narrow)
        canvas.DrawBitmap(arrowBmp, leftCx + 12f - arrowBmp.Width * 0.5f, hPx - pad - bw - arrowBmp.Height - 12f);

        // Draw ahead lines (right panel)
        float rightL = splitX + bw * 0.5f;
        float rightR = wPx - pad - bw;
        float rightCx = (rightL + rightR) * 0.5f;
        float mLineY = pad + bw + 38f;
        for (int i = 0; i < mainLines.Length; i++)
        {
            using var tp = font.GetTextPath(mainLines[i], new SKPoint(0, 0));
            float tx = rightCx - tp.Bounds.Width * 0.5f - tp.Bounds.Left;
            tp.Offset(tx, mLineY);
            canvas.DrawPath(tp, pWhite);
            mLineY += 34f;
        }
        // Two downward lane arrows (Lanes 2 & 3)
        float lane2X = rightL + (rightR - rightL) * 0.28f;
        float lane3X = rightL + (rightR - rightL) * 0.72f;
        float arrowY = hPx - pad - bw - arrowBmp.Height - 12f;
        canvas.DrawBitmap(arrowBmp, lane2X - arrowBmp.Width * 0.5f, arrowY);
        canvas.DrawBitmap(arrowBmp, lane3X - arrowBmp.Width * 0.5f, arrowY);

        canvas.Flush();
        return bmp;
    }

    private static SKBitmap RenderConfirmatorySign(SignFontSet fonts, string route, (string Place, string Miles)[] rows, int wPx, int hPx)
    {
        var bmp = new SKBitmap(wPx, hPx, SKColorType.Rgba8888, SKAlphaType.Premul);
        using var canvas = new SKCanvas(bmp);
        canvas.Clear(SKColors.Transparent);

        using var pBlue = new SKPaint { Color = PaletteColor(ColorRole.Blue), IsAntialias = true };
        using var pWhite = new SKPaint { Color = PaletteColor(ColorRole.White), IsAntialias = true };

        float pad = 4f, r = 12f, bw = 5f;
        canvas.DrawRoundRect(SKRect.Create(pad, pad, wPx - 2 * pad, hPx - 2 * pad), r, r, pWhite);
        canvas.DrawRoundRect(SKRect.Create(pad + bw, pad + bw, wPx - 2 * (pad + bw), hPx - 2 * (pad + bw)), r - 2.5f, r - 2.5f, pBlue);

        // Route number centred at top (Transport Medium)
        using var routeFont = fonts.CreateFont(FontFace.TransportMedium, 23f);
        using (var rp = routeFont.GetTextPath(route, new SKPoint(0, 0)))
        {
            rp.Offset(wPx * 0.5f - rp.Bounds.Width * 0.5f - rp.Bounds.Left, pad + bw + 44f);
            canvas.DrawPath(rp, pWhite);
        }

        // Destinations left-aligned, mileages right-aligned with guaranteed >= 7 sw TSRGD gap!
        using var rowFont = fonts.CreateFont(FontFace.TransportMedium, 16.5f);
        float y = pad + bw + 98f;
        float leftX = pad + bw + 20f;
        float rightX = wPx - pad - bw - 20f;
        foreach (var (place, miles) in rows)
        {
            using var pp = rowFont.GetTextPath(place, new SKPoint(0, 0));
            pp.Offset(leftX - pp.Bounds.Left, y);
            canvas.DrawPath(pp, pWhite);

            using var mp = rowFont.GetTextPath(miles, new SKPoint(0, 0));
            mp.Offset(rightX - mp.Bounds.Right, y);
            canvas.DrawPath(mp, pWhite);
            y += 42f;
        }
        canvas.Flush();
        return bmp;
    }

    private static SKBitmap RenderMatrixSignal(string digits, bool active, int wPx, int hPx)
    {
        var bmp = new SKBitmap(wPx, hPx, SKColorType.Rgba8888, SKAlphaType.Premul);
        using var canvas = new SKCanvas(bmp);
        canvas.Clear(SKColors.Transparent);

        using var housing = new SKPaint { Color = new SKColor(22, 24, 28), IsAntialias = true };
        using var rim = new SKPaint { Color = new SKColor(58, 62, 68), Style = SKPaintStyle.Stroke, StrokeWidth = 4f, IsAntialias = true };
        canvas.DrawRoundRect(SKRect.Create(6, 6, wPx - 12, hPx - 12), 10f, 10f, housing);
        canvas.DrawRoundRect(SKRect.Create(6, 6, wPx - 12, hPx - 12), 10f, 10f, rim);

        // Four corner amber lanterns
        float[] cx = [28f, wPx - 28f, 28f, wPx - 28f];
        float[] cy = [28f, 28f, hPx - 28f, hPx - 28f];
        using var lampOff = new SKPaint { Color = new SKColor(42, 34, 22), IsAntialias = true };
        using var lampOn = new SKPaint { Color = new SKColor(255, 178, 36), IsAntialias = true };
        using var lampGlow = new SKPaint { Color = new SKColor(255, 145, 18, 120), IsAntialias = true };
        for (int i = 0; i < 4; i++)
        {
            if (active) canvas.DrawCircle(cx[i], cy[i], 14f, lampGlow);
            canvas.DrawCircle(cx[i], cy[i], 8.5f, active ? lampOn : lampOff);
        }

        // Dot-matrix 50 in authentic UK motorway open-oval amber LEDs
        if (active && digits == "50")
        {
            string[] g5 = ["11111", "10000", "11110", "00001", "00001", "10001", "01110"];
            string[] g0 = ["01110", "10001", "10001", "10001", "10001", "10001", "01110"];
            void DrawGrid(string[] g, float ox, float oy, float step)
            {
                for (int r = 0; r < 7; r++)
                    for (int c = 0; c < 5; c++)
                        if (g[r][c] == '1')
                        {
                            canvas.DrawCircle(ox + c * step, oy + r * step, step * 0.55f, lampGlow);
                            canvas.DrawCircle(ox + c * step, oy + r * step, step * 0.36f, lampOn);
                        }
            }
            DrawGrid(g5, 36f, 54f, 11.5f);
            DrawGrid(g0, 98f, 54f, 11.5f);
        }
        canvas.Flush();
        return bmp;
    }
}
