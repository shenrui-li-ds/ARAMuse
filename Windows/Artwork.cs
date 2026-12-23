using System.Text.Json.Nodes;

namespace ARAMuse;

// Use the same Data Dragon sheets and 48px crops as MayhemCore on macOS.
sealed class Artwork : IDisposable
{
    readonly string bundle = Directory.EnumerateDirectories(AppContext.BaseDirectory, "*MayhemCore.resources").Single();
    readonly Dictionary<int,JsonNode> items;
    readonly Dictionary<string,JsonNode> heroes;
    readonly Dictionary<string,Bitmap> sheets = new();
    readonly Dictionary<JsonNode,Bitmap> icons = new();
    public Bitmap Mark { get; }

    public Artwork(JsonNode catalog)
    {
        Mark = new Bitmap(Path.Combine(bundle,"ARAMuseMark.png"));
        items = JsonNode.Parse(File.ReadAllText(Path.Combine(bundle,"items.json")))!.AsArray()
            .ToDictionary(n=>n!["id"]!.GetValue<int>(),n=>n!);
        heroes = catalog["champions"]!.AsArray().ToDictionary(n=>n!["name"]!.ToString(),n=>n!);
    }

    Bitmap? Crop(JsonNode? row)
    {
        if (row==null) return null;
        if (icons.TryGetValue(row,out var icon)) return icon;
        var file=row["sprite"]!.ToString();
        if (!sheets.TryGetValue(file,out var sheet))
        {
            var path=Path.Combine(bundle,file);
            if (!File.Exists(path)) return null;
            sheets[file]=sheet=new Bitmap(path);
        }
        var area=new Rectangle(row["x"]!.GetValue<int>(),row["y"]!.GetValue<int>(),48,48);
        if (!new Rectangle(Point.Empty,sheet.Size).Contains(area)) return null;
        return icons[row]=sheet.Clone(area,System.Drawing.Imaging.PixelFormat.Format32bppPArgb);
    }

    public Bitmap? Item(int id) => Crop(items.GetValueOrDefault(id));
    public Bitmap? Portrait(string name) => Crop(heroes.GetValueOrDefault(name));
    public string Name(int id) => items.GetValueOrDefault(id)?["name"]?.ToString() ?? (id==0 ? "" : $"Unknown item #{id}");
    public void Dispose()
    {
        Mark.Dispose();
        foreach (var bitmap in icons.Values) bitmap.Dispose();
        foreach (var sheet in sheets.Values) sheet.Dispose();
    }
}
