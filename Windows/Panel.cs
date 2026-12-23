using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Text.Json.Nodes;

namespace ARAMuse;

sealed partial class Overlay
{
    static readonly Color Ink = Color.FromArgb(13,18,30), Mint = Color.FromArgb(101,237,209),
        Frost = Color.FromArgb(171,193,219), Gold = Color.FromArgb(255,205,116),
        White = Color.White, Slate = Color.FromArgb(36,41,54), Coral = Color.FromArgb(255,144,144);
    readonly Artwork art;
    const int PanelWidth=420, HeaderHeight=118, PlanHeight=300, ShopHeight=214;
    bool HasCards => data?["offers"]?[0]?.ToString().Length>0;
    int SlotCount => data?["offers"]?.AsArray().Count ?? 3;
    int CardsHeight => HasCards ? 70 + 108 * SlotCount : 94;
    int PanelHeight => HeaderHeight + (planOpen ? PlanHeight : 0) + (cardsOpen ? CardsHeight : 0)
        + ShopHeight + (cardsOpen || planOpen ? 65 : 16);
    float scale=1;

    void ResizePanel(bool initial=false)
    {
        if (WindowState==FormWindowState.Minimized) return;
        var screen=(initial ? Screen.PrimaryScreen! : Screen.FromControl(this)).WorkingArea;
        // Keep the same scale as the sections fold, including on a short display.
        scale=Math.Min(DeviceDpi/96f*.90f,Math.Min(screen.Height*.88f/1091f,(screen.Width-24)/(float)PanelWidth));
        var size=new Size((int)Math.Ceiling(PanelWidth*scale),(int)Math.Ceiling(PanelHeight*scale));
        if (initial || size!=ClientSize) {
            keyboard=-1;
            ClientSize=size;
            using var shape=Rounded(new RectangleF(0,0,size.Width,size.Height),19*scale);
            Region=new Region(shape);
            if (initial) Location=new Point(screen.Right-Width-20,screen.Top+Math.Max(12,(screen.Height-(int)(1091*scale))/2));
            else if (WindowState==FormWindowState.Normal)
                Location=new Point(Math.Clamp(Left,screen.Left,screen.Right-Width),Math.Clamp(Top,screen.Top,screen.Bottom-Height));
        }
        Invalidate();
    }

    static GraphicsPath Rounded(RectangleF area,float radius)
    {
        var shape=new GraphicsPath();
        float d=2*radius;
        shape.AddArc(area.Left,area.Top,d,d,180,90);
        shape.AddArc(area.Right-d,area.Top,d,d,270,90);
        shape.AddArc(area.Right-d,area.Bottom-d,d,d,0,90);
        shape.AddArc(area.Left,area.Bottom-d,d,d,90,90);
        shape.CloseFigure();
        return shape;
    }

    static void Box(Graphics g,Rectangle rect,Color fill,int radius=11,Color? border=null)
    {
        using var path=Rounded(rect,radius);
        using var brush=new SolidBrush(fill);
        g.FillPath(brush,path);
        if (border.HasValue) {
            using var pen=new Pen(border.Value);
            g.DrawPath(pen,path);
        }
    }

    static void LabelText(Graphics g,string text,int x,int y,int width,float size,Color color,
        bool bold=false,StringAlignment align=StringAlignment.Near)
    {
        using var font=new Font("Segoe UI",size,bold ? FontStyle.Bold : FontStyle.Regular,GraphicsUnit.Pixel);
        using var brush=new SolidBrush(color);
        using var format=new StringFormat(StringFormat.GenericTypographic) {
            Alignment=align, LineAlignment=StringAlignment.Center, Trimming=StringTrimming.EllipsisCharacter,
            FormatFlags=StringFormatFlags.NoWrap
        };
        g.DrawString(text,font,brush,new RectangleF(x,y-12,width,24),format);
    }

    const StringAlignment RightAlign=StringAlignment.Far, Center=StringAlignment.Center;
    static string Money(int value) => value.ToString("N0")+"g";
    static int Number(JsonNode node,string key) => node[key]?.GetValue<int>() ?? 0;
    static int[] Items(JsonNode plan) => plan["path"]?.AsArray().Select(n=>n!.GetValue<int>()).ToArray() ?? [];
    string Field(string key) => data?[key]?.ToString() ?? "";
    string Status => error!="" ? error : Field("warning")!="" ? Field("warning") :
        mode=="Live" ? data?["live"]?.GetValue<bool>()!=true ? "Waiting for League" :
        data["stale"]!.GetValue<bool>() ? "Reconnecting" : !scan ? "Scan paused" : $"Live  ·  {frames} frames"
        : mode=="Demo" ? "Example match" : "Manual teams";

    void IconTile(Graphics g, Bitmap? image, string label, int x,int y,int size, bool highlight=false)
    {
        var rect=new Rectangle(x,y,size,size);
        int radius=size/4;
        if (image!=null) {
            using var clip=Rounded(rect,radius);
            var saved=g.Save();
            g.SetClip(clip,CombineMode.Intersect);
            g.DrawImage(image,rect);
            g.Restore(saved);
        } else {
            Box(g,rect,Color.FromArgb(25,White),radius);
            if (label!="") LabelText(g,"?",x,y+size/2,size,13,Frost,true,Center);
        }
        Box(g,rect,Color.Transparent,radius,highlight ? Mint : Color.FromArgb(79,White));
        if (label!="") Hit(rect,label);
    }

    void ItemTile(Graphics g,int id,int x,int y,int size) => IconTile(g,art.Item(id),art.Name(id),x,y,size);

    protected override void OnPaint(PaintEventArgs e)
    {
        if (WindowState==FormWindowState.Minimized) return;
        PaintPanel(e.Graphics,scale);
    }

    void PaintPanel(Graphics g,float zoom)
    {
        hits.Clear();
        g.ScaleTransform(zoom,zoom);
        g.SmoothingMode=SmoothingMode.AntiAlias;
        g.InterpolationMode=InterpolationMode.HighQualityBicubic;
        g.TextRenderingHint=TextRenderingHint.AntiAliasGridFit;
        using var wash=new LinearGradientBrush(new Rectangle(0,0,PanelWidth,PanelHeight),Ink,Ink,65f);
        wash.InterpolationColors=new ColorBlend {
            Colors=[Color.FromArgb(25,50,56),Ink,Ink,Color.FromArgb(25,33,59)],Positions=[0,.28f,.72f,1] };
        g.FillRectangle(wash,0,0,PanelWidth,PanelHeight);
        Header(g);
        if (data==null) {
            LabelText(g,Status,19,150,382,13,Frost);
            return;
        }
        int y=HeaderHeight;
        if (planOpen) { Plan(g,y); y+=PlanHeight; }
        if (cardsOpen) { Offers(g,y); y+=CardsHeight; }
        Shop(g,y);
        if (planOpen || cardsOpen) Footer(g,y+ShopHeight+12);
        if (keyboard>=0 && keyboard<hits.Count) {
            using var pen=new Pen(White,1) { DashStyle=DashStyle.Dot };
            g.DrawRectangle(pen,hits[keyboard].Bounds);
        }
    }

    void Header(Graphics g)
    {
        g.DrawImage(art.Mark,new Rectangle(16,11,36,36));
        LabelText(g,"ARA",57,29,49,20,White,true);
        LabelText(g,"Muse",100,29,58,20,Mint,true);
        LabelText(g,mode=="Demo" ? "D E M O" : "M A Y H E M",164,30,87,10,Mint,true);
        LabelText(g,planOpen || cardsOpen ? "↘" : "↖",257,28,35,21,White,true,Center);
        Hit(new(255,9,39,38),"Fold or expand both sections",()=>{
            foldAt=0; planOpen=cardsOpen=!(planOpen || cardsOpen); ResizePanel();
        });
        LabelText(g,"−",296,28,34,22,White,false,Center);
        Hit(new(296,9,34,38),"Minimize",()=>WindowState=FormWindowState.Minimized);
        LabelText(g,"•••",332,28,36,15,Mint,true,Center);
        Hit(new(332,9,36,38),"Settings, teams and scanning",Settings);
        LabelText(g,"×",370,28,34,21,Frost,false,Center);
        Hit(new(370,9,34,38),"Close ARAMuse",Close);

        LabelText(g,(planOpen?"⌄  ":"›  ")+"Game Plan",19,65,106,13,Mint,true);
        LabelText(g,(cardsOpen?"⌄  ":"›  ")+"Augments",128,65,106,13,Mint,true);
        Hit(new(16,48,108,32),"Toggle Game Plan",()=>{ foldAt=0; planOpen=!planOpen; ResizePanel(); });
        Hit(new(125,48,110,32),"Toggle Augments",()=>{ cardsOpen=!cardsOpen; ResizePanel(); });
        if (!planOpen && data!=null) {
            LabelText(g,Status,231,65,169,12,error!="" ? Coral : Frost,true,RightAlign);
            Hit(new(232,48,170,32),Status,Settings);
        }
        LabelText(g,"◷   Timing",19,99,108,13,Mint,true);
        var haste=Field("haste");
        LabelText(g,(haste=="" ? "" : haste+" · ")+"Cooldowns and anvils  ›",134,99,267,12,Frost,true,RightAlign);
        Hit(new(17,83,386,32),"Spell cooldowns and anvil budget",()=>Details("timing"));
    }

    void Plan(Graphics g,int y)
    {
        Box(g,new(19,y+2,179,36),Color.FromArgb(100,Color.Black),9);
        string[] modes=["Live","Manual","Demo"];
        int x=22;
        foreach (var name in modes) {
            int width=name=="Manual" ? 68 : name=="Live" ? 48 : 57;
            var rect=new Rectangle(x,y+5,width,30);
            if (mode==name) Box(g,rect,Color.FromArgb(60,White),7);
            LabelText(g,name,x,y+20,width,12,mode==name ? White : Frost,true,Center);
            Hit(rect,name,()=>{ if (mode!=name) ChangeMode(name); });
            x+=width;
        }
        LabelText(g,"●",205,y+20,16,12,mode=="Live" && scan && data!["live"]!.GetValue<bool>() ? Mint : Gold);
        LabelText(g,Status,221,y+20,180,12,error!="" ? Coral : Frost,true,RightAlign);
        Hit(new(202,y,200,40),Status+(Field("online")=="" ? "" : " · Online "+Field("online")),Settings);
        LabelText(g,"Y O U R  T E A M",19,y+56,143,10,Mint,true);
        LabelText(g,Values("allies")[0] is "" ? "Select champion" : Values("allies")[0],19,y+76,145,14,White,true);
        LabelText(g,"E N E M I E S",19,y+110,136,10,Coral,true);
        Hit(new(18,y+41,384,91),"Edit teams",()=>Edit(true));
        for (int side=0;side<2;side++) {
            var names=Values(side==0?"allies":"enemies");
            for (int j=0;j<5;j++) {
                var hero=names.ElementAtOrDefault(j) ?? "";
                IconTile(g,art.Portrait(hero),hero,177+j*47,y+46+45*side,36,side==0 && j==0);
            }
        }
        Box(g,new(19,y+136,382,117),Slate,12);
        LabelText(g,"◎",32,y+157,23,18,Mint,true);
        LabelText(g,"G A M E  P L A N",57,y+157,165,10,Frost,true);
        LabelText(g,"Tactics ↗",289,y+157,99,12,Mint,true,RightAlign);
        Hit(new(282,y+137,116,37),"Matchup tactics",()=>Details("tactics"));
        LabelText(g,Field("style"),32,y+185,354,16,White,true);
        LabelText(g,Field("action"),32,y+210,354,12.5f,Frost,true);
        LabelText(g,"ϟ   "+Field("spike"),32,y+233,354,12.5f,Gold,true);
        Hit(new(21,y+174,377,79),Field("action")+"\n"+Field("spike")+"\nChoose build path",StrategyMenu);
        Box(g,new(19,y+260,382,33),Color.FromArgb(26,49,56),8);
        LabelText(g,"◎  "+risk,30,y+276,100,12,Mint,true);
        LabelText(g,Field("plan")=="" ? "Auto strategy" : Field("plan"),132,y+276,238,11.5f,White,true);
        LabelText(g,"⌄",377,y+275,20,15,Mint,true);
        Hit(new(18,y+258,384,37),"Risk, build path and strategy",StrategyMenu);
    }

    void Offers(Graphics g,int y)
    {
        LabelText(g,"A U G M E N T S",19,y+17,160,10.5f,Frost,true);
        LabelText(g,"Edit cards",204,y+17,91,12,Mint,true,RightAlign);
        Hit(new(199,y,100,32),"Edit cards and picks",()=>Edit(false));
        LabelText(g,"Next round",304,y+17,97,12,Frost,true,RightAlign);
        Hit(new(304,y,98,32),"Clear current offers",async ()=>await Send(new {choose=-1}));
        if (!HasCards) {
            Box(g,new(19,y+35,382,49),Slate);
            LabelText(g,mode=="Live" && scan ? "Waiting for cards   ·   Enter manually  ›" : "Add cards to compare  ›",
                25,y+59,370,13,Frost,true,Center);
            Hit(new(19,y+35,382,49),"Enter offers manually",()=>Edit(false));
            return;
        }
        for (int i=0;i<SlotCount;i++) Card(g,i,y+36+i*108);
        LabelText(g,"⟳  "+Field("roll"),19,y+CardsHeight-21,382,12.5f,Gold,true);
        Hit(new(18,y+CardsHeight-37,384,33),Field("roll"));
    }

    void Card(Graphics g,int i,int y)
    {
        var card=data!["cards"]![i]!;
        string name=Values("offers")[i];
        var best=Number(data,"best")==i;
        var roll=Number(data,"reroll")==i;
        var accent=best ? Mint : roll ? Gold : Frost;
        var rect=new Rectangle(19,y,382,101);
        Box(g,rect,best ? Color.FromArgb(28,57,61) : Color.FromArgb(32,38,49),12,best ? Mint : Color.FromArgb(43,White));
        Hit(rect,name+" · "+card["score"]+" fit\n"+card["preview"]+"\n"+card["odds"],()=>Details("cards",i));
        Box(g,new(31,y+15,27,30),Color.FromArgb(41,accent),7);
        LabelText(g,(i+1).ToString(),31,y+30,27,14,accent,true,Center);
        LabelText(g,name,69,y+18,224,14.5f,White,true);
        int tier=Number(card,"tier");
        LabelText(g,card["rarity"]+" · "+(tier<0 ? card["score"]+" fit" : "Champion tier "+tier),69,y+38,171,11.5f,Frost,true);
        string fit=best ? "Top fit" : roll ? "Reroll?" : card["fit"]!.ToString();
        LabelText(g,fit,291,y+18,97,12,accent,true,RightAlign);
        var odds=card["improvement"]!.ToString();
        LabelText(g,card["spent"]!.GetValue<bool>() ? "Spent  ·  Why?" : (odds=="" ? "" : odds+"  ·  ")+"Why?",
            234,y+38,154,11.5f,Mint,true,RightAlign);
        var plan=card["shopping"]!;
        int[] path=Items(plan);
        if (path.Length==0) {
            LabelText(g,plan["reason"]?.ToString() ?? "Choose your champion for item previews",69,y+69,316,12,Frost);
            return;
        }
        LabelText(g,"↳",68,y+61,16,14,Frost);
        for (int j=0;j<path.Length;j++) ItemTile(g,path[j],85+23*j,y+51,19);
        LabelText(g,art.Name(path[0]),156,y+61,166,11.5f,Frost,true);
        LabelText(g,"≈"+Money(Number(plan,"remaining")),318,y+61,70,12,Gold,true,RightAlign);
        LabelText(g,plan["rates"]!.ToString(),69,y+85,230,11.3f,Frost,true);
        LabelText(g,"Build · Why?",299,y+85,89,11.5f,Mint,true,RightAlign);
        Hit(new(295,y+74,104,26),"Upcoming purchases for "+name,()=>BuildDetails(plan,name));
    }

    void Shop(Graphics g,int y)
    {
        var plan=data!["shopping"]!;
        int next=Number(plan,"next"), price=Number(plan,"price"), gold=Number(data,"gold");
        var path=Items(plan);
        var bag=data["bag"]!.AsArray();
        Box(g,new(19,y,382,ShopHeight),Color.FromArgb(38,42,58),13,Color.FromArgb(48,White));
        LabelText(g,"▤",32,y+21,22,17,Mint,true);
        LabelText(g,"N E X T  B U Y",56,y+21,154,10.5f,Frost,true);
        LabelText(g,gold<0 ? "Gold unknown" : "◉   "+Money(gold),231,y+21,157,13,Gold,true,RightAlign);
        if (next!=0) {
            Hit(new(24,y+31,371,106),Field("build")+"\n"+plan["reason"],()=>BuildDetails(plan,Values("allies")[0]));
            ItemTile(g,next,32,y+35,43);
            LabelText(g,art.Name(next),85,y+46,227,15.5f,White,true);
            LabelText(g,"≈"+Money(price),314,y+46,74,13,Gold,true,RightAlign);
            string affordability=gold<0 ? "" : price>gold ? "Save "+Money(price-gold) : "Affordable";
            LabelText(g,affordability,85,y+68,92,11.5f,price>gold ? Gold : Mint,true);
            if (path.Length>0 && path[0]!=next)
                LabelText(g,"→  "+art.Name(path[0])+" · target stats ↓",gold<0 ? 85 : 173,y+68,gold<0 ? 303 : 215,11.3f,Frost,true);
            LabelText(g,plan["rates"]!.ToString(),32,y+96,252,11.8f,Frost,true);
            LabelText(g,"Build · Why?",286,y+96,102,12,Mint,true,RightAlign);
            LabelText(g,plan["reason"]!.ToString(),32,y+121,355,12,Frost);
        } else {
            LabelText(g,plan["reason"]?.ToString() ?? "Choose your champion to see a shopping plan.",32,y+72,355,13,Frost);
        }
        using var pen=new Pen(Color.FromArgb(79,White));
        g.DrawLine(pen,32,y+136,388,y+136);
        LabelText(g,"Build",32,y+155,37,12,Frost,true);
        for (int j=0;j<path.Length;j++) ItemTile(g,path[j],67+29*j,y+143,24);
        LabelText(g,"Bag",193,y+155,30,12,Frost,true);
        for (int j=0;j<6;j++) ItemTile(g,j<bag.Count ? bag[j]!.GetValue<int>() : 0,223+j*28,y+144,22);
        string picks=Join("picks");
        LabelText(g,picks=="" ? "No picks recorded" : picks,32,y+190,258,12,Frost,true);
        LabelText(g,"✎  Edit picks",290,y+190,98,12,Mint,true,RightAlign);
        Hit(new(24,y+172,369,36),picks=="" ? "Edit picks" : picks,()=>Edit(false));
    }

    void Footer(Graphics g,int y)
    {
        bool demo=mode=="Demo";
        int slot=Enumerable.Range(0,SlotCount).Reverse().FirstOrDefault(i=>!data!["cards"]![i]!["spent"]!.GetValue<bool>(),-1);
        bool canRoll=HasCards && slot>=0;
        string primary=demo ? canRoll ? $"⟳   Simulate reroll #{slot+1}" : "No rerolls available"
            : mode=="Live" ? scan ? "Ⅱ   Pause scanning" : "▷   Resume scanning" : "Edit teams";
        bool enabled=!demo || canRoll;
        var first=new Rectangle(19,y,266,40);
        Box(g,first,enabled ? Mint : Slate);
        LabelText(g,primary,19,y+20,266,14,enabled ? Ink : Frost,true,Center);
        if (enabled) Hit(first,primary,async ()=>{
            if (demo) {
                var offers=Values("offers");
                offers[slot]=new[]{"Recursion","Firebrand","Scopier Weapons","Magic Missile"}[slot];
                await Send(new {offers});
            } else if (mode=="Live") ToggleScan();
            else Edit(true);
        });
        var second=new Rectangle(295,y,106,40);
        Box(g,second,Color.FromArgb(54,61,81));
        LabelText(g,demo ? "Reset demo" : "Edit cards",295,y+20,106,12,White,true,Center);
        Hit(second,demo ? "Reset demo" : "Edit cards",()=>{ if (demo) ChangeMode("Demo"); else Edit(false); });
    }

    // Exercise both layouts without starting a live poll, a screen capture or a history write.
    internal void Preview(JsonNode demo,JsonNode four,bool save)
    {
        TestOpacityMenu();
        mode="Demo";
        Apply(demo);
        void RenderState(string file) {
            using var image=new Bitmap(PanelWidth,PanelHeight);
            using var g=Graphics.FromImage(image);
            PaintPanel(g,1);
            if (save) image.Save(file,System.Drawing.Imaging.ImageFormat.Png);
        }
        RenderState("demo-windows.png");
        var item=Number(demo["shopping"]!,"next");
        if (art.Item(item)==null || art.Portrait("Jinx")==null || art.Item(-1)!=null)
            throw new Exception("Sprite lookup failed");
        Apply(Task.Run(()=>engine.Send(new {mode="Demo", choose=0})).GetAwaiter().GetResult());
        if (cardsOpen || planOpen) throw new Exception("Pick did not fold panel");
        RenderState("picked-windows.png");
        mode="Live";
        planOpen=cardsOpen=true;
        Apply(four);
        RenderState("four-windows.png");
        Apply(Task.Run(()=>engine.Send(new {mode})).GetAwaiter().GetResult());
        RenderState("waiting-windows.png");
    }
}
