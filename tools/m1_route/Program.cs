using M1Baker;

// The M1's route, baked from open map data into app/environments/routes/m1_route.bin and m1_route_meta.json
// (docs/environments/roadway.md; the sign faces are tools/m1_signs).
//
//   dotnet run --project tools/m1_route -c Release -- <data folder> <output folder>
//
// The data folder holds (read only, none of it is in this repository):
//   great-britain-260322.osm.pbf        OpenStreetMap, Great Britain extract (ODbL 1.0)
//   eng-wal-30m-geo.tif                 30 m bare-earth elevation, England and Wales, geographic (GEDTM30, CC-BY 4.0)
//   eng-wal-30m-geo.surroundcolour      land-cover colour on the same grid (ESA WorldCover 2021, CC-BY 4.0)
// Give a scratch folder as the output and compare before replacing the files in app/environments/routes.
if (args.Length < 2)
{
    Console.Error.WriteLine("usage: m1_route <data folder> <output folder>");
    return 2;
}
Directory.CreateDirectory(args[1]);
RouteExtractor.Run(args[0], args[1]);
return 0;
