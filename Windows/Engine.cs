using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace ARAMuse;

sealed class Engine : IDisposable
{
    readonly Process child;
    readonly SemaphoreSlim pipe = new(1);

    public Engine(string? folder)
    {
        var info = new ProcessStartInfo(Path.Combine(AppContext.BaseDirectory, "Advisor.exe")) {
            UseShellExecute = false, RedirectStandardInput = true, RedirectStandardOutput = true,
            CreateNoWindow = true, StandardInputEncoding = new UTF8Encoding(false),
            StandardOutputEncoding = Encoding.UTF8, WorkingDirectory = AppContext.BaseDirectory
        };
        if (folder != null) info.Environment["ARAMUSE_DATA"] = folder;
        child = Process.Start(info) ?? throw new InvalidOperationException("Advisor could not start");
    }

    public async Task<JsonNode> Send(object command)
    {
        await pipe.WaitAsync();
        try
        {
            await child.StandardInput.WriteLineAsync(JsonSerializer.Serialize(command));
            var response = await child.StandardOutput.ReadLineAsync().WaitAsync(TimeSpan.FromSeconds(25));
            if (response == null) throw new IOException("Advisor stopped. Check your Swift installation.");
            var data = JsonNode.Parse(response)!;
            if (data["error"] != null) throw new InvalidDataException(data["error"]!.ToString());
            return data;
        }
        catch (TimeoutException)
        {
            child.Kill();
            throw;
        }
        finally { pipe.Release(); }
    }

    public void Dispose()
    {
        if (!child.HasExited) child.StandardInput.Close();
        child.Dispose();
    }
}
