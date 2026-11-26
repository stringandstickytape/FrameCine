using M1Signs;

// dotnet run --project tools/m1_signs -p:SignLibrary=<FableRoadSignLibrary> -- <FableRoadSignLibrary> <repository>
// The sign library is compiled in from its sources (nothing is written there); it must be a copy that has
// CountdownMarkerSpec, MapSignSpec and DirectionArrowSpec.
if (args.Length < 2)
{
    Console.Error.WriteLine("usage: m1_signs <FableRoadSignLibrary> <repository>");
    return 2;
}
string routes = Path.Combine(args[1], "app", "environments", "routes");
SignAtlasBaker.Run(args[0], Path.Combine(routes, "m1_route_meta.json"), routes,
    Path.Combine(Path.GetTempPath(), "m1_signs_qa"));
return 0;
