using System.Net.Http.Json;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace ARAMuse;

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        try
        {
            if (args.Contains("--smoke"))
            {
                using var engine = new Engine(null);
                var demo = engine.Send(new { mode = "Demo" }).GetAwaiter().GetResult();
                if (demo["allies"]![0]!.ToString() != "Jinx") throw new Exception("Demo failed");
                using var scanner = new Scanner();
                using var image = new Bitmap(2160, 290);
                string[] names = ["Nightstalking", "With Haste", "Arcane Axiom", "BEES!!!"];
                using (var g = Graphics.FromImage(image))
                {
                    g.Clear(Color.Black);
                    using var font = new Font("Arial", 30, FontStyle.Bold);
                    for (int i = 0; i < names.Length; i++)
                        g.DrawString(names[i],font,Brushes.White,270+540*i-g.MeasureString(names[i],font).Width/2,110);
                }
                var words = scanner.Recognize(image);
                var sample = new {
                    activePlayer = new { riotId="test" },
                    allPlayers = new[] { new { riotId="test", team="ORDER", championName="Jinx" } },
                    gameData = new {gameTime=42, gameMode="KIWI"}
                };
                engine.Send(new {mode="Live", game=sample}).GetAwaiter().GetResult();
                engine.Send(new {lines=words}).GetAwaiter().GetResult();
                var row = engine.Send(new {lines=words}).GetAwaiter().GetResult();
                if (!row["offers"]!.AsArray().Select(v=>v!.ToString()).SequenceEqual(names))
                    throw new Exception("OCR failed " + JsonSerializer.Serialize(words));
                using var panel = new Overlay(true);
                panel.Preview(demo, row, args.Contains("--preview"));
                foreach (var game in new[] { new Rectangle(0,0,3440,1440), new Rectangle(-1920,120,1920,1080) }) {
                    var center=game.Left+game.Width/2;
                    int step=(int)(game.Height*16.0/9*.191);
                    for (int i=0;i<3;i++)
                        if (CardMouse.Slot(game,new Point(center+(i-1)*step,game.Top+game.Height/2))!=i)
                            throw new Exception("Card alignment failed");
                    for (int i=0;i<4;i++)
                        if (CardMouse.Slot(game,new Point(center+(int)((i-1.5)*step),game.Top+game.Height/2),4)!=i)
                            throw new Exception("Four-card alignment failed");
                    if (CardMouse.Slot(game,new Point(center,game.Top+game.Height*3/4))!=null)
                        throw new Exception("Click outside card accepted");
                }
                panel.TestWindowRecovery();
                return 0;
            }
            using var instance = new Mutex(true, "Local\\ARAMuse", out bool first);
            if (!first) return 0;
            Application.Run(new Overlay());
            return 0;
        }
        catch (Exception e)
        {
            if (args.Contains("--smoke")) File.WriteAllText("smoke-error.txt", e.ToString());
            else MessageBox.Show(e.Message, "ARAMuse");
            return 1;
        }
    }
}

sealed partial class Overlay : Form
{
    const int ToggleId = 1, WmHotkey = 0x0312;
    const uint ModAlt = 1, ModControl = 2, ModNoRepeat = 0x4000;
    const int ShowMinimizedNoActivate = 7, ShowNormalNoActivate = 4;
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr hwnd, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr hwnd, int id);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd, int command);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr hwnd, int index);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point point);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int width, int height, uint flags);
    bool shortcutRegistered;
    bool leagueFocused;
    long checkFocusAt;

    void KeepAboveLeague(long now)
    {
        if (now < checkFocusAt) return;
        checkFocusAt = now + 250;
        bool focused=!Game.Foreground().IsEmpty;
        if (!focused) click=null;
        // Keep the panel pinned even before the game starts or while switching apps.
        // Only raise an already-pinned panel if League gained focus or covers it.
        if (Visible && Enabled && WindowState!=FormWindowState.Minimized) {
            bool covered=focused && WindowFromPoint(PointToScreen(new Point(40,40)))==GetForegroundWindow();
            RestoreAboveGame(focused && (!leagueFocused || covered));
        }
        leagueFocused=focused;
    }

    void RestoreAboveGame(bool raise)
    {
        const int ExtendedStyle = -20, TopmostStyle = 8;
        const uint NoSize = 1, NoMove = 2, NoActivate = 16;
        const uint flags=NoSize | NoMove | NoActivate;
        // Repeating HWND_TOPMOST alone can succeed without restoring WS_EX_TOPMOST.
        if ((GetWindowLong(Handle, ExtendedStyle) & TopmostStyle)==0) {
            SetWindowPos(Handle, new IntPtr(-2), 0, 0, 0, 0, flags); // HWND_NOTOPMOST
            SetWindowPos(Handle, IntPtr.Zero, 0, 0, 0, 0, flags);    // HWND_TOP
        } else if (!raise) return;
        SetWindowPos(Handle, new IntPtr(-1), 0, 0, 0, 0, flags);
    }

    internal void TestWindowRecovery()
    {
        // Exercise a hidden window without activating it or changing the running app.
        if (!SetWindowPos(Handle,new IntPtr(-2),0,0,0,0,0x13) || (GetWindowLong(Handle,-20)&8)!=0)
            throw new Exception("Could not simulate losing topmost");
        RestoreAboveGame(false);
        if ((GetWindowLong(Handle,-20)&8)==0) throw new Exception("Topmost recovery failed");
    }

    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        shortcutRegistered = RegisterHotKey(Handle, ToggleId, ModControl | ModAlt | ModNoRepeat, (uint)Keys.F);
        Text = "ARAMuse   /   MAYHEM    ·    Ctrl+Alt+F " + (shortcutRegistered ? "toggle" : "unavailable");
    }

    protected override void OnHandleDestroyed(EventArgs e)
    {
        WatchClicks(false);
        if (shortcutRegistered) UnregisterHotKey(Handle, ToggleId);
        shortcutRegistered = false;
        base.OnHandleDestroyed(e);
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg==0x00FF && watching && CardMouse.LeftPressed(m.LParam))
            CardClick(CardMouse.EventPoint(),Environment.TickCount64);
        if (m.Msg == WmHotkey && m.WParam == ToggleId && shortcutRegistered)
        {
            // Keep the game in focus and the taskbar button available as a fallback.
            if (Enabled && !editing)
                ShowWindow(Handle, WindowState == FormWindowState.Minimized
                    ? ShowNormalNoActivate : ShowMinimizedNoActivate);
            return;
        }
        base.WndProc(ref m);
    }

    static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ARAMuse");
    static readonly string Resources = Path.Combine(AppContext.BaseDirectory,"Resources");
    readonly Engine engine;
    readonly HttpClient client = Game.Client(Path.Combine(Resources,"riotgames.cer"));
    readonly Lazy<Scanner> scanner = new(() => new Scanner());
    readonly System.Windows.Forms.Timer tick = new() { Interval=35 };
    readonly ToolTip hint = new() { InitialDelay=200, ReshowDelay=80, ShowAlways=true };
    readonly string[] champions, augments;
    readonly string offline = Path.Combine(Folder,"offline");
    JsonNode? data;
    bool polling, reading, down, editing, scan=true, online;
    bool planOpen=true, cardsOpen=true;
    string mode="Live", risk="Adaptive";
    int generation, frames;
    long pollAt, scanAt, clickedAt, foldAt;
    int? click;
    Rectangle lastGame;
    string error = "";

    public Overlay(bool preview=false)
    {
        engine = new Engine(preview ? null : Folder);
        BackColor = Ink;
        DoubleBuffered = true;
        AutoScaleMode = AutoScaleMode.None;
        FormBorderStyle = FormBorderStyle.None;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        var catalog = JsonNode.Parse(File.ReadAllText(Path.Combine(Resources,"catalog.json")))!;
        string[] Names(string key) => catalog[key]!.AsArray().Select(v=>v!["name"]!.ToString()).Order().ToArray();
        champions = Names("champions");
        augments = Names("augments");
        art = new Artwork(catalog);
        online = !File.Exists(offline);
        Load += (_,_)=>ResizePanel(true);
        bool minimized=false;
        Resize += (_,_)=>{
            bool restore=minimized && WindowState==FormWindowState.Normal;
            minimized=WindowState==FormWindowState.Minimized;
            if (restore) BeginInvoke(()=>ResizePanel());
        };
        DpiChanged += (_,_)=>BeginInvoke(()=>ResizePanel());
        Shown += async (_,_)=> { await Send(new {mode}); if (!IsDisposed) tick.Start(); };
        tick.Tick += Tick;
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing && !IsDisposed) {
            WatchClicks(false);
            tick.Dispose();
            generation++;
            client.Dispose();
            engine.Dispose();
            hint.Dispose();
            art.Dispose();
            if (!reading && scanner.IsValueCreated) scanner.Value.Dispose();
        }
        base.Dispose(disposing);
    }

    async void ChangeMode(string next)
    {
        generation++;
        mode=next;
        pollAt=foldAt=0;
        frames=0;
        click=null;
        error="";
        planOpen=cardsOpen=true;
        await Send(new {mode,resetDemo=mode=="Demo"});
    }

    string[] Values(string key) => data![key]!.AsArray().Select(v=>v!.ToString()).ToArray();
    string Join(string key) => string.Join(" · ",Values(key).Where(v=>v.Length>0));
    void Apply(JsonNode result)
    {
        var previous=data;
        data=result;
        AccessibleName="ARAMuse · "+Status;
        AccessibleDescription=Join("offers")+" | Next buy "+Field("buy")+" | "+Field("build")+" | Picks "+Join("picks");
        // Arm immediately on confirmation, without waiting for another timer tick.
        WatchClicks(ShouldWatch);
        if (result["live"]!.GetValue<bool>() && previous?["live"]?.GetValue<bool>()!=true) {
            planOpen=true;
            foldAt=Environment.TickCount64+8000;
        }
        if (previous?["live"]?.GetValue<bool>()==true && !result["live"]!.GetValue<bool>()) {
            planOpen=cardsOpen=true;
            foldAt=0;
        }
        if (previous!=null && Values("offers")[0]!="" && !JsonNode.DeepEquals(result["offers"],previous["offers"]))
            cardsOpen=true;
        if (previous!=null && result["picks"]!.AsArray().Count>previous["picks"]!.AsArray().Count && Values("offers")[0]=="")
            planOpen=cardsOpen=false;
        ResizePanel();
    }

    async Task Send(object request)
    {
        int before=generation;
        try {
            var result=await engine.Send(request);
            if (before!=generation || IsDisposed) return;
            Apply(result);
        } catch(Exception e) { if (!IsDisposed) { error=e.Message; Invalidate(); } }
    }

    async void Details(string key,int i=-1)
    {
        if(data==null) return;
        if(i<0) { MessageBox.Show(this,data[key]!.ToString(),Text); return; }
        var name=data["offers"]![i]!.ToString();
        if(name=="") { Edit(false); return; }
        editing=true;
        var choice=MessageBox.Show(this,data[key]![i]!["why"]+"\n\nRecord this pick?",name,MessageBoxButtons.YesNo);
        if(choice==DialogResult.Yes && i<SlotCount && data["offers"]![i]!.ToString()==name) await Send(new { choose=i });
        editing=false;
    }
    async void Edit(bool roster)
    {
        if (data==null) return;
        editing=true;
        using var dialog = new Form { Text=roster ? "Manual teams · your champion first" : "Cards and picks",
            ClientSize=new Size(335,roster?450:390), StartPosition=FormStartPosition.CenterParent, TopMost=true,
            AutoScaleMode=AutoScaleMode.Dpi, Font=Font };
        string[] Fields(string key,int count,string label,int offset)
        {
            var values=Values(key);
            for(int i=0;i<count;i++) {
                int y=12+(i+offset)*39;
                dialog.Controls.Add(new Label { Text=label+" "+(i+1),Left=14,Top=y+4,Width=78 });
                var box = new ComboBox { Name=key+i,Left=93,Top=y,Width=225,DropDownStyle=ComboBoxStyle.DropDownList };
                box.Items.Add("");
                box.Items.AddRange(roster ? champions : augments);
                box.SelectedItem=values.ElementAtOrDefault(i) ?? "";
                dialog.Controls.Add(box);
            }
            return Enumerable.Range(0,count).Select(i=>key+i).ToArray();
        }
        var first=roster?Fields("allies",5,"Ally",0):Fields("offers",4,"Offer",0);
        var second=roster?Fields("enemies",5,"Enemy",5):Fields("picks",4,"Picked",4);
        var save=new Button { Text=roster?"Use Manual":"Save",Left=186,Top=dialog.ClientSize.Height-46,Width=130,Height=34,DialogResult=DialogResult.OK };
        dialog.Controls.Add(save);
        if(dialog.ShowDialog(this)==DialogResult.OK) {
            string[] Read(string[] keys)=>keys.Select(k=>dialog.Controls[k]!.Text).ToArray();
            if(roster) {
                mode="Manual"; generation++;
                await Send(new {mode="Manual",allies=Read(first),enemies=Read(second)});
            } else {
                var offers=Read(first);
                if(offers[3]=="") offers=offers[..3];
                if(offers.Any(x=>x!="") && (offers.Contains("") || offers.Distinct().Count()!=offers.Length))
                    MessageBox.Show(this,"Choose three or four distinct offers in order, or clear them all.");
                else await Send(new {offers,picks=Read(second).Where(x=>x!="").ToArray(),choose=offers.Contains("")?(int?)-1:null});
            }
        }
        editing=false;
    }

    bool ShouldWatch => mode=="Live" && scan && !editing && data?["visible"]?.GetValue<bool>()==true
        && data["live"]!.GetValue<bool>() && !lastGame.IsEmpty && leagueFocused;

    void Tick(object? sender, EventArgs e)
    {
        var now=Environment.TickCount64;
        KeepAboveLeague(now);
        if (foldAt!=0 && now>=foldAt && !editing) {
            foldAt=0;
            planOpen=false;
            ResizePanel();
        }
        bool track=ShouldWatch;
        WatchClicks(track);
        if (mode!="Live" || editing) return;
        if (!polling && now>=pollAt) {
            pollAt=now+4000;
            _=Poll(generation);
        }
        if (!scan || data?["live"]?.GetValue<bool>()!=true) return;
        if (track && !watching) {
            bool pressed=Game.MouseDown;
            if (pressed && !down) CardClick(Cursor.Position,now);
            down=pressed;
        }
        if (!reading && now>=scanAt) {
            scanAt=now+(track ? 270 : 550);
            _=ReadFrame(generation);
        }
    }

    async Task Poll(int token)
    {
        polling=true;
        try {
            var game=await client.GetFromJsonAsync<JsonElement>("https://127.0.0.1:2999/liveclientdata/allgamedata");
            if (generation!=token) return;
            await Send(new {game,online=online});
        }
        catch(Exception e) when (e is HttpRequestException or TaskCanceledException or JsonException) {
            if (generation==token) await Send(new {failed=true,running=Game.Running()});
        }
        finally { polling=false; }
    }

    async Task ReadFrame(int token)
    {
        reading=true;
        try {
            var game=Game.Foreground();
            if (game.IsEmpty) {
                if (!lastGame.IsEmpty) await Send(new { pause=true });
                lastGame=Rectangle.Empty;
                click=null;
                return;
            }
            lastGame=game;
            // Associate a click only with a capture started after that click.
            var nowOfCapture=Environment.TickCount64;
            var candidate=nowOfCapture-clickedAt<1800?click:null;
            click=null;
            var lines=await Task.Run(()=>scanner.Value.Read(game));
            if (generation!=token || !scan || Game.Foreground()!=game || editing) {
                click=null;
                if (generation==token && !IsDisposed) await Send(new {pause=true});
                return;
            }
            frames++;
            // Accelerate the second read of a possible row as well as confirmed offers.
            if (lines.Count>=3) scanAt=Math.Min(scanAt,nowOfCapture+270);
            await Send(new {lines,click=candidate});
        }
        catch(Exception e) {
            if (IsDisposed) return;
            error="Scan paused · "+e.Message;
            scan=false;
            click=null;
            await Send(new {pause=true});
        }
        finally { reading=false; }
    }
}
