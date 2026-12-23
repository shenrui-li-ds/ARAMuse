namespace ARAMuse;

sealed partial class Overlay
{
    record Target(Rectangle Bounds,string Tip,Action? Run);
    readonly List<Target> hits=new();
    int keyboard=-1;
    Point? drag;
    string tooltip="";

    void Hit(Rectangle bounds,string tip,Action? run=null) => hits.Add(new(bounds,tip,run));
    Target? At(Point point,bool clickable=false) => hits.LastOrDefault(h=>
        (!clickable || h.Run!=null) && h.Bounds.Contains((int)(point.X/scale),(int)(point.Y/scale)));

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        if (drag is Point start) {
            Location=new Point(Left+e.X-start.X,Top+e.Y-start.Y);
            return;
        }
        Cursor=At(e.Location,true)!=null ? Cursors.Hand : e.Y<48*scale ? Cursors.SizeAll : Cursors.Default;
        string text=At(e.Location)?.Tip ?? "";
        if (text!=tooltip) hint.SetToolTip(this,tooltip=text);
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        base.OnMouseDown(e);
        keyboard=-1;
        if (e.Button==MouseButtons.Left && e.Y<48*scale && At(e.Location,true)==null) {
            drag=e.Location;
            Capture=true;
        }
    }

    protected override void OnMouseCaptureChanged(EventArgs e)
    {
        base.OnMouseCaptureChanged(e);
        if (!Capture) drag=null;
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        base.OnMouseUp(e);
        if (drag!=null) { drag=null; Capture=false; return; }
        if (e.Button==MouseButtons.Right) Settings();
        else if (e.Button==MouseButtons.Left) At(e.Location,true)?.Run?.Invoke();
    }

    protected override bool ProcessCmdKey(ref Message msg,Keys keyData)
    {
        if (keyData==Keys.Tab || keyData==(Keys.Tab|Keys.Shift)) {
            int step=keyData==Keys.Tab ? 1 : -1;
            for (int i=0;i<hits.Count;i++) {
                keyboard=(keyboard+hits.Count+step)%hits.Count;
                if (hits[keyboard].Run!=null) break;
            }
            Invalidate();
            return true;
        }
        if ((keyData==Keys.Enter || keyData==Keys.Space) && keyboard>=0 && keyboard<hits.Count) {
            hits[keyboard].Run?.Invoke();
            return true;
        }
        return base.ProcessCmdKey(ref msg,keyData);
    }

    void ToggleScan()
    {
        scan=!scan;
        click=null;
        if (scan) error="";
        _=Send(new {pause=true});
    }

    sealed class DarkMenu : ToolStripProfessionalRenderer
    {
        protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) => e.Graphics.Clear(Slate);
        protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e)
        {
            if (!e.Item.Selected) return;
            using var brush=new SolidBrush(Color.FromArgb(41,76,80));
            e.Graphics.FillRectangle(brush,new Rectangle(Point.Empty,e.Item.Size));
        }
        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
        {
            e.TextColor=e.Item.Selected ? Mint : White;
            base.OnRenderItemText(e);
        }
    }

    ContextMenuStrip MenuPanel()
    {
        var menu=new ContextMenuStrip { BackColor=Slate, ForeColor=White, ShowImageMargin=false,
            Renderer=new DarkMenu() };
        menu.Closed+=(_,_)=>{ if (IsHandleCreated) BeginInvoke(menu.Dispose); };
        return menu;
    }

    static void Command(ToolStripItemCollection list,string text,Action run,bool selected=false)
    {
        var entry=new ToolStripMenuItem((selected ? "✓  " : "     ")+text.Replace("&","&&"));
        entry.Click+=(_,_)=>run();
        list.Add(entry);
    }

    void Settings()
    {
        SettingsMenu().Show(this,new Point((int)(215*scale),(int)(45*scale)));
    }

    ContextMenuStrip SettingsMenu()
    {
        var menu=MenuPanel();
        var list=menu.Items;
        Command(list,"Scan cards",ToggleScan,scan);
        Command(list,"Online champion lookup",()=>{
            try {
                Directory.CreateDirectory(Folder);
                if (online) File.WriteAllText(offline,"");
                else File.Delete(offline);
                online=!online;
            } catch (Exception e) when (e is IOException or UnauthorizedAccessException) {
                error=e.Message;
                Invalidate();
            }
        },online);
        Command(list,"Edit teams",()=>Edit(true));
        Command(list,"Edit cards and picks",()=>Edit(false));
        Command(list,"Build path and strategy",StrategyMenu);
        list.Add(new ToolStripSeparator());
        list.Add(new ToolStripLabel("     Overlay opacity") { ForeColor=Mint });
        foreach (int pct in new[]{40,55,70,85,100})
            Command(list,pct==100 ? "Off (100%)" : pct+"%",()=>Opacity=pct/100.0,(int)Math.Round(Opacity*100)==pct);
        list.Add(new ToolStripSeparator());
        Command(list,"Minimize"+(shortcutRegistered ? "    Ctrl+Alt+F" : "    Shortcut unavailable"),()=>WindowState=FormWindowState.Minimized);
        Command(list,"Quit ARAMuse",Close);
        return menu;
    }

    void TestOpacityMenu()
    {
        foreach (int pct in new[]{40,55,70,85,100}) {
            using var menu=SettingsMenu();
            string label=pct==100 ? "Off (100%)" : pct+"%";
            var item=menu.Items.OfType<ToolStripMenuItem>().Single(i=>i.Text!.EndsWith(label));
            item.PerformClick();
            using var updated=SettingsMenu();
            if (Math.Round(Opacity*100)!=pct || !updated.Items.OfType<ToolStripMenuItem>().Any(i=>i.Text=="✓  "+label))
                throw new Exception("Opacity menu selection failed");
        }
    }

    void BuildDetails(System.Text.Json.Nodes.JsonNode plan,string title)
    {
        var targets=plan["targets"]!.AsArray();
        using var dialog=new Form {
            Text=title+" · Upcoming purchases", StartPosition=FormStartPosition.CenterParent,
            ClientSize=new Size(390,Math.Min(545,targets.Count*92+74)), TopMost=true,
            BackColor=Ink, ForeColor=White, AutoScaleDimensions=new SizeF(96,96), AutoScaleMode=AutoScaleMode.Dpi,
            MinimizeBox=false, MaximizeBox=false, FormBorderStyle=FormBorderStyle.FixedDialog, KeyPreview=true
        };
        dialog.KeyDown+=(_,e)=>{ if (e.KeyCode==Keys.Escape) dialog.Close(); };
        using var heading=new Font("Segoe UI",10,FontStyle.Bold);
        using var body=new Font("Segoe UI",9);
        var list=new Panel { Dock=DockStyle.Fill, AutoScroll=true };
        dialog.Controls.Add(list);
        void Line(string text,int x,int y,int height,Color color,bool bold=false)
        {
            list.Controls.Add(new Label { Text=text, Left=x, Top=y, Width=358-x, Height=height, ForeColor=color,
                Font=bold ? heading : body, UseMnemonic=false, AutoEllipsis=true });
        }
        int y=12;
        foreach (var target in targets) {
            int id=Number(target!,"id");
            list.Controls.Add(new PictureBox { Image=art.Item(id), SizeMode=PictureBoxSizeMode.Zoom,
                Bounds=new Rectangle(15,y+2,38,38), AccessibleName=art.Name(id) });
            Line(art.Name(id),64,y,21,White,true);
            Line(target!["rates"]!.ToString(),64,y+22,20,Frost);
            Line(target["reason"]!.ToString(),15,y+44,38,Mint);
            y+=84;
            if (target["small"]!.GetValue<bool>()) {
                Line("Small sample · Limited weight",15,y,19,Gold);
                y+=21;
            }
        }
        Line("OP.GG · ARAM Mayhem · Champion results across augments. Boots have a separate pick rate. These rates do not predict your chance of winning.",15,y,76,Frost);
        editing=true;
        try { dialog.ShowDialog(this); }
        finally { editing=false; }
    }

    void StrategyMenu()
    {
        if (data==null) return;
        var menu=MenuPanel();
        var list=menu.Items;
        foreach (string value in new[]{"Adaptive","High Roll","Consistent"})
            Command(list,value,async ()=>{ risk=value; await Send(new {risk}); },risk==value);
        void Options(string collection,string key,string automatic,Func<string,Task> send) {
            list.Add(new ToolStripSeparator());
            Command(list,automatic,async ()=>await send(""),Field(key)=="");
            foreach (var option in data[collection]!.AsArray()) {
                var id=option!["id"]!.ToString();
                Command(list,option["name"]!.ToString(),async ()=>await send(id),Field(key)==id);
            }
        }
        Options("paths","route","Auto path",route=>Send(new {route}));
        Options("strategies","pin","Auto strategy",pin=>Send(new {pin}));
        menu.Show(this,new Point((int)(85*scale),(int)((planOpen ? 410 : 80)*scale)));
    }
}
