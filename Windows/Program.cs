using System.Net.Http.Json;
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
                using var image = new Bitmap(1620, 260);
                string[] names = ["Magic Missile", "Tank Engine", "Critical Rhythm"];
                using (var g = Graphics.FromImage(image))
                {
                    g.Clear(Color.Black);
                    using var font = new Font("Arial", 30, FontStyle.Bold);
                    for (int i = 0; i < 3; i++) g.DrawString(names[i],font,Brushes.White,540*i+65,100);
                }
                var words = scanner.Recognize(image);
                if (!words.Select(w => w.text).SequenceEqual(names))
                    throw new Exception("OCR failed " + JsonSerializer.Serialize(words));
                using var panel = new Overlay();
                panel.CreateControl();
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

sealed class Overlay : Form
{
    static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ARAMuse");
    static readonly string Resources = Path.Combine(AppContext.BaseDirectory,"Resources");
    static readonly Color Mint = Color.FromArgb(107,237,207);
    static readonly Color Slate = Color.FromArgb(32,43,62);
    readonly Engine engine = new(Folder);
    readonly HttpClient client = Game.Client(Path.Combine(Resources,"riotgames.cer"));
    readonly Lazy<Scanner> scanner = new(() => new Scanner());
    readonly FlowLayoutPanel stack = new() { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown,
        WrapContents = false, AutoScroll = true, Padding = new Padding(10) };
    readonly ComboBox mode = ListBoxFor(98), risk = ListBoxFor(110), path = ListBoxFor(170), pin = ListBoxFor(174);
    readonly CheckBox scan = new() { Text="Scan cards", Width=110, Checked=true };
    readonly CheckBox online = new() { Text="Online", Width=85 };
    readonly Label status = Line(38), teams = Line(53), strategy = Line(76), advice = Line(43), buy = Line(66);
    readonly Button[] cards = new Button[3];
    readonly System.Windows.Forms.Timer tick = new() { Interval=35 };
    readonly ToolTip hint = new();
    readonly string[] champions, augments;
    JsonNode? data;
    bool updating, polling, reading, down, editing;
    int generation, frames;
    long pollAt, scanAt, clickedAt;
    int? click;
    Rectangle lastGame;
    string error = "";

    static ComboBox ListBoxFor(int width) => new() { Width=width, DropDownStyle=ComboBoxStyle.DropDownList, DropDownWidth=320 };
    static Label Line(int height) => new() { Width=354, Height=height, TextAlign=ContentAlignment.MiddleLeft, AutoEllipsis=true };
    static Button ActionButton(string text,int width,EventHandler action)
    {
        var button = new Button { Text=text, Width=width, Height=32, BackColor=Slate, ForeColor=Color.White,
            FlatStyle=FlatStyle.Flat, Cursor=Cursors.Hand };
        button.FlatAppearance.BorderSize=0;
        button.Click += action;
        return button;
    }
    void Row(params Control[] fields)
    {
        var row = new FlowLayoutPanel { Width=362, Height=39, WrapContents=false };
        row.Controls.AddRange(fields);
        stack.Controls.Add(row);
    }

    public Overlay()
    {
        Text = "ARAMuse   /   MAYHEM";
        BackColor = Color.FromArgb(14,22,37);
        ForeColor = Color.WhiteSmoke;
        Font = new Font("Segoe UI", 10);
        AutoScaleMode = AutoScaleMode.Dpi;
        TopMost = true;
        StartPosition = FormStartPosition.Manual;
        var screen = Screen.PrimaryScreen!.WorkingArea;
        ClientSize = new Size(395,Math.Min(736,screen.Height-65));
        Location = new Point(screen.Right-Width-12,screen.Top+12);
        Controls.Add(stack);
        var catalog = JsonNode.Parse(File.ReadAllText(Path.Combine(Resources,"catalog.json")))!;
        string[] Names(string key) => catalog[key]!.AsArray().Select(v=>v!["name"]!.ToString()).Order().ToArray();
        champions = Names("champions");
        augments = Names("augments");
        mode.Items.AddRange(["Live","Manual","Demo"]);
        risk.Items.AddRange(["Adaptive","High Roll","Consistent"]);
        mode.SelectedIndex = risk.SelectedIndex = 0;
        var opacity = ListBoxFor(121);
        opacity.Items.AddRange(["100% • Off","85%","70%","55%","40%"]);
        opacity.SelectedIndex = 0;
        opacity.SelectedIndexChanged += (_,_) => Opacity = 1 - .15 * opacity.SelectedIndex;
        Row(mode,risk,opacity);
        var offline = Path.Combine(Folder,"offline");
        online.Checked = !File.Exists(offline);
        online.CheckedChanged += (_,_) => {
            try {
                Directory.CreateDirectory(Folder);
                if (online.Checked) File.Delete(offline);
                else File.WriteAllText(offline,"");
            } catch (IOException e) { status.Text = e.Message; }
        };
        hint.SetToolTip(online,"Check arammayhem.com at match start using your champion ID.");
        Row(scan,online,ActionButton("Teams",68,(_,_)=>Edit(true)),ActionButton("Cards",67,(_,_)=>Edit(false)));
        status.ForeColor=Mint;
        stack.Controls.AddRange([status,teams]);
        Row(path,pin);
        stack.Controls.Add(strategy);
        for (int i=0;i<3;i++)
        {
            int slot=i;
            var card=ActionButton("",351,(_,_)=>Details("cards",slot));
            card.Height=71;
            card.TextAlign=ContentAlignment.MiddleLeft;
            card.Padding=new Padding(7,0,0,0);
            cards[i]=card;
            stack.Controls.Add(card);
        }
        advice.ForeColor=Mint;
        stack.Controls.AddRange([advice,buy]);
        Row(ActionButton("Build · Why?",114,(_,_)=>Details("why")),
            ActionButton("Timing",84,(_,_)=>Details("timing")),
            ActionButton("Edit picks",124,(_,_)=>Edit(false)));
        Row(ActionButton("Next round",112,async (_,_)=>await Send(new {choose=-1})),
            ActionButton("Tactics",87,(_,_)=>Details("tactics")),
            ActionButton("Compact",121,(_,_)=>{
                teams.Visible = strategy.Visible = path.Parent!.Visible = !teams.Visible;
                ClientSize = new Size(ClientSize.Width,Math.Min(screen.Height-65,
                    (int)((teams.Visible ? 736 : 555)*DeviceDpi/96.0)));
            }));
        Shown += async (_,_)=> { await Send(new {mode="Live"}); tick.Start(); };
        mode.SelectedIndexChanged += async (_,_)=>{
            generation++;
            pollAt=0;
            frames=0;
            click=null;
            error="";
            await Send(new {mode=mode.Text});
        };
        scan.CheckedChanged += async (_,_)=> {
            click=null;
            if (scan.Checked) error="";
            await Send(new {pause=true});
        };
        risk.SelectedIndexChanged += async (_,_)=>await Send(new {risk=risk.Text});
        path.SelectedIndexChanged += async (_,_)=> { if (!updating) await Send(new {route=(path.SelectedItem as Choice)?.Id}); };
        pin.SelectedIndexChanged += async (_,_)=> { if (!updating) await Send(new {pin=(pin.SelectedItem as Choice)?.Id}); };
        tick.Tick += Tick;
        FormClosed += (_,_)=> {
            tick.Stop();
            generation++;
            client.Dispose();
            engine.Dispose();
            if (!reading && scanner.IsValueCreated) scanner.Value.Dispose();
        };
    }

    record Choice(string Id,string Name) { public override string ToString() => Name; }
    void Choices(ComboBox box,string key,string title,string selected)
    {
        if (box.DroppedDown) return;
        var list = data![key]!.AsArray().Select(c=>new Choice(c!["id"]!.ToString(),c["name"]!.ToString()))
            .Prepend(new Choice("",title)).ToArray();
        if (!box.Items.Cast<Choice>().SequenceEqual(list)) {
            box.Items.Clear();
            box.Items.AddRange(list);
        }
        box.SelectedIndex=Math.Max(0,Array.FindIndex(list,c=>c.Id==selected));
    }
    string[] Values(string key) => data![key]!.AsArray().Select(v=>v!.ToString()).ToArray();
    string Join(string key) => string.Join(" · ",Values(key).Where(v=>v.Length>0));
    void Render()
    {
        if (data == null) return;
        updating=true;
        try {
            Choices(path,"paths","Auto path",data["route"]!.ToString());
            Choices(pin,"strategies","Auto strategy",data["pin"]!.ToString());
        } finally { updating=false; }
        var live = data["live"]!.GetValue<bool>();
        var label = mode.Text!="Live" ? mode.Text : !live ? "Waiting for League" :
            data["stale"]!.GetValue<bool>() ? "Reconnecting" : $"Live   ·   {frames} frames";
        status.Text = label + (data["online"]!.ToString()=="" ? "" : "   ·   Online "+data["online"])
            + "\n" + (error.Length>0 ? error : data["warning"]!.ToString());
        teams.Text = "Allies   "+Join("allies")+"\nEnemy   "+Join("enemies");
        strategy.Text = $"{data["style"]}   {data["plan"]}\n{data["action"]}\n{data["spike"]}";
        for(int i=0;i<3;i++) {
            var offer=data["offers"]![i]!.ToString();
            var card=data["cards"]![i]!;
            bool best=data["best"]!.GetValue<int>()==i;
            cards[i].ForeColor = best ? Mint : ForeColor;
            cards[i].Text = offer=="" ? $"  {i+1}   Waiting for card" :
                $"{(best ? "★ " : "")}{offer}    ·    {card["score"]} fit\n{card["preview"]}\n{card["odds"]}";
        }
        advice.Text = data["roll"]+"\nPicks   "+Join("picks");
        var gold=data["gold"]!.GetValue<int>();
        buy.Text = "Next   "+data["buy"]+(gold<0 ? "" : $"    •    {gold}g held")+"\n"+data["build"];
    }
    async Task Send(object request)
    {
        int before=generation;
        try {
            var result=await engine.Send(request);
            if (before!=generation || IsDisposed) return;
            data=result;
            Render();
        } catch(Exception e) { if (!IsDisposed) status.Text=e.Message; }
    }
    async void Details(string key,int i=-1)
    {
        if(data==null) return;
        if(i<0) { MessageBox.Show(this,data[key]!.ToString(),Text); return; }
        var name=data["offers"]![i]!.ToString();
        if(name=="") { Edit(false); return; }
        editing=true;
        var choice=MessageBox.Show(this,data[key]![i]!["why"]+"\n\nRecord this pick?",name,MessageBoxButtons.YesNo);
        if(choice==DialogResult.Yes && data["offers"]![i]!.ToString()==name) await Send(new { choose=i });
        editing=false;
    }
    async void Edit(bool roster)
    {
        if (data==null) return;
        editing=true;
        using var dialog = new Form { Text=roster ? "Manual teams · your champion first" : "Cards and picks",
            ClientSize=new Size(335,roster?450:354), StartPosition=FormStartPosition.CenterParent, TopMost=true,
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
        var first=roster?Fields("allies",5,"Ally",0):Fields("offers",3,"Offer",0);
        var second=roster?Fields("enemies",5,"Enemy",5):Fields("picks",4,"Picked",3);
        var save=new Button { Text=roster?"Use Manual":"Save",Left=186,Top=dialog.ClientSize.Height-46,Width=130,Height=34,DialogResult=DialogResult.OK };
        dialog.Controls.Add(save);
        if(dialog.ShowDialog(this)==DialogResult.OK) {
            string[] Read(string[] keys)=>keys.Select(k=>dialog.Controls[k]!.Text).ToArray();
            if(roster) {
                mode.Text="Manual";
                await Send(new {mode="Manual",allies=Read(first),enemies=Read(second)});
            } else {
                var offers=Read(first);
                if(offers.Any(x=>x!="") && (offers.Contains("") || offers.Distinct().Count()!=3))
                    MessageBox.Show(this,"Choose three different offers or clear all three.");
                else await Send(new {offers,picks=Read(second).Where(x=>x!="").ToArray(),choose=offers.Contains("")?(int?)-1:null});
            }
        }
        editing=false;
    }

    void Tick(object? sender, EventArgs e)
    {
        if (mode.Text!="Live" || editing) return;
        var now=Environment.TickCount64;
        if (!polling && now>=pollAt) {
            pollAt=now+4000;
            _=Poll(generation);
        }
        if (!scan.Checked || data?["live"]?.GetValue<bool>()!=true) return;
        bool pressed=Game.MouseDown;
        if (pressed && !down && data["visible"]!.GetValue<bool>() && !lastGame.IsEmpty && Game.Foreground()==lastGame) {
            var point=Cursor.Position;
            var band=Scanner.TitleBand(lastGame);
            var x=.18+.64*(point.X-band.Left)/band.Width;
            var y=(point.Y-lastGame.Top)/(double)lastGame.Height;
            int slot=(int)Math.Round((x-.5)/.19)+1;
            if (slot is >=0 and <=2 && Math.Abs(x-(.31+slot*.19))<.084 && y>.25 && y<.61) {
                click=slot;
                clickedAt=now;
            }
        }
        down=pressed;
        if (!reading && now>=scanAt) {
            scanAt=now+550;
            _=ReadFrame(generation);
        }
    }

    async Task Poll(int token)
    {
        polling=true;
        try {
            var game=await client.GetFromJsonAsync<JsonElement>("https://127.0.0.1:2999/liveclientdata/allgamedata");
            if (generation!=token) return;
            await Send(new {game,online=online.Checked});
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
            var lines=await Task.Run(()=>scanner.Value.Read(game));
            if (generation!=token || !scan.Checked || Game.Foreground()!=game || editing) {
                click=null;
                if (generation==token && !IsDisposed) await Send(new {pause=true});
                return;
            }
            frames++;
            var candidate=Environment.TickCount64-clickedAt<1800?click:null;
            click=null;
            await Send(new {lines,click=candidate});
        }
        catch(Exception e) {
            if (IsDisposed) return;
            error="Scan paused · "+e.Message;
            scan.Checked=false;
        }
        finally { reading=false; }
    }
}
