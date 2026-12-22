using System.Diagnostics;
using System.Drawing.Imaging;
using System.Net.Security;
using System.Runtime.InteropServices;
using System.Security.Cryptography.X509Certificates;
using Tesseract;

namespace ARAMuse;

static class Game
{
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr window, out Rectangle bounds);
    [DllImport("user32.dll")] static extern bool ClientToScreen(IntPtr window, ref System.Drawing.Point point);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    internal static bool MouseDown => GetAsyncKeyState(1) < 0;

    internal static Rectangle Foreground()
    {
        var window = GetForegroundWindow();
        GetWindowThreadProcessId(window, out uint pid);
        if (pid == 0 || pid == Environment.ProcessId) return Rectangle.Empty;
        try
        {
            using var process = Process.GetProcessById((int)pid);
            if (process.ProcessName != "League of Legends") return Rectangle.Empty;
            var origin = System.Drawing.Point.Empty;
            if (GetClientRect(window, out var bounds) && ClientToScreen(window, ref origin)
                && bounds.Width >= 800 && bounds.Height >= 450)
                return new Rectangle(origin, bounds.Size);
        }
        catch (ArgumentException) { }
        catch (InvalidOperationException) { }
        catch (System.ComponentModel.Win32Exception) { }
        return Rectangle.Empty;
    }

    internal static bool Running()
    {
        var games = Process.GetProcessesByName("League of Legends");
        foreach (var process in games) process.Dispose();
        return games.Length > 0;
    }

    internal static HttpClient Client(string ca)
    {
        var root = new X509Certificate2(ca);
        var handler = new HttpClientHandler { AllowAutoRedirect = false, UseProxy = false, UseCookies = false };
        handler.ServerCertificateCustomValidationCallback = (request, leaf, chain, errors) =>
        {
            if (request.RequestUri is not { Scheme: "https", Host: "127.0.0.1", Port: 2999 }
                || leaf?.GetNameInfo(X509NameType.SimpleName, false) != "rclient") return false;
            using var local = new X509Chain();
            local.ChainPolicy.TrustMode = X509ChainTrustMode.CustomRootTrust;
            local.ChainPolicy.CustomTrustStore.Add(root);
            local.ChainPolicy.DisableCertificateDownloads = true;
            local.ChainPolicy.RevocationMode = X509RevocationMode.NoCheck;
            if (chain != null) local.ChainPolicy.ExtraStore.AddRange(chain.ChainPolicy.ExtraStore);
            return local.Build(leaf);
        };
        return new HttpClient(handler) { Timeout = TimeSpan.FromSeconds(3) };
    }
}

record Title(string text, double x, double y);

sealed class Scanner : IDisposable
{
    readonly TesseractEngine engine = new(Path.Combine(AppContext.BaseDirectory, "tessdata"), "eng", EngineMode.LstmOnly);
    public void Dispose() => engine.Dispose();

    internal List<Title> Read(Rectangle game)
    {
        // Only the band containing the three titles crosses into the OCR worker.
        var area = TitleBand(game);
        using var band = new Bitmap(area.Width, area.Height);
        using (var g = Graphics.FromImage(band))
        {
            if (Game.Foreground() != game) return [];
            g.CopyFromScreen(area.Location, System.Drawing.Point.Empty, area.Size);
        }
        return Recognize(band);
    }

    internal static Rectangle TitleBand(Rectangle game)
    {
        // HUD elements stay centered on ultrawide displays.
        int width = (int)(Math.Min(game.Width, game.Height * 16.0 / 9) * .64);
        return new Rectangle(game.Left + (game.Width-width)/2, game.Top + (int)(game.Height * .32),
            width, (int)(game.Height * .19));
    }

    internal List<Title> Recognize(Bitmap band)
    {
        var hits = new List<Title>();
        // Normalize the title font size across HUD resolutions. Invert light text on dark cards.
        int width = 540;
        int height = (int)(width * 3.0 * band.Height / band.Width);
        using var attrs = new ImageAttributes();
        attrs.SetColorMatrix(new ColorMatrix(new float[][] {
            [-1,0,0,0,0], [0,-1,0,0,0], [0,0,-1,0,0], [0,0,0,1,0], [1,1,1,0,1]
        }));
        for (int i = 0; i < 3; i++)
        {
            using var tile = new Bitmap(width, height, PixelFormat.Format24bppRgb);
            using (var g = Graphics.FromImage(tile))
                g.DrawImage(band, new Rectangle(0,0,width,height), band.Width*i/3,0,band.Width/3,band.Height,GraphicsUnit.Pixel,attrs);
            using var stream = new MemoryStream();
            tile.Save(stream, System.Drawing.Imaging.ImageFormat.Png);
            using var pix = Pix.LoadFromMemory(stream.ToArray());
            using var page = engine.Process(pix, PageSegMode.SparseText);
            using var iterator = page.GetIterator();
            iterator.Begin();
            do
            {
                const PageIteratorLevel level = PageIteratorLevel.TextLine;
                var text = iterator.GetText(level)?.Trim();
                if (string.IsNullOrEmpty(text) || iterator.GetConfidence(level) < 55 ||
                    !iterator.TryGetBoundingBox(level, out var box)) continue;
                var y = .32 + .19 * (box.Y1 + box.Y2) / (2.0 * height);
                hits.Add(new Title(text, .18 + .64*(i+.5)/3, y));
            } while (iterator.Next(PageIteratorLevel.TextLine));
        }
        return hits;
    }
}
