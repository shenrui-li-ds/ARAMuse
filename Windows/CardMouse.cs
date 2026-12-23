using System.Runtime.InteropServices;

namespace ARAMuse;

// Receive mouse button edges even when a press and release fit between timer ticks.
// No keyboard registration, input suppression, injection or game process access.
static class CardMouse
{
    [StructLayout(LayoutKind.Sequential)]
    struct Device
    {
        public ushort Page, Usage;
        public uint Flags;
        public IntPtr Target;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct Header
    {
        public uint Type, Size;
        public IntPtr Device, Param;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MousePacket
    {
        public Header Header;
        public uint Flags;
        public ushort Buttons, ButtonData;
        public uint RawButtons;
        public int X,Y;
        public uint Extra;
    }

    [DllImport("user32.dll")] static extern bool RegisterRawInputDevices(ref Device device,uint count,uint size);
    [DllImport("user32.dll")] static extern uint GetRawInputData(IntPtr input,uint command,out MousePacket packet,ref uint size,uint headerSize);
    [DllImport("user32.dll")] static extern uint GetMessagePos();

    public static bool Listen(IntPtr window)
    {
        const uint Remove=1, InputSink=0x100;
        var mouse=new Device { Page=1, Usage=2, Flags=window==IntPtr.Zero ? Remove : InputSink, Target=window };
        return RegisterRawInputDevices(ref mouse,1,(uint)Marshal.SizeOf<Device>());
    }

    public static bool LeftPressed(IntPtr input)
    {
        const uint Input=0x10000003;
        uint bytes=(uint)Marshal.SizeOf<MousePacket>();
        var count=GetRawInputData(input,Input,out var packet,ref bytes,(uint)Marshal.SizeOf<Header>());
        return count==Marshal.SizeOf<MousePacket>() && packet.Header.Type==0 && (packet.Buttons & 1)!=0;
    }

    public static Point EventPoint()
    {
        uint p=GetMessagePos();
        return new Point((short)p,(short)(p>>16));
    }

    public static int? Slot(Rectangle game,Point point,int count=3)
    {
        if (!game.Contains(point)) return null;
        var band=Scanner.TitleBand(game);
        var x=.10+.80*(point.X-band.Left)/band.Width;
        var y=(point.Y-game.Top)/(double)game.Height;
        double left=.5-(count-1)*.191/2;
        int index=(int)Math.Round((x-left)/.191);
        return index>=0 && index<count && Math.Abs(x-(left+index*.191))<.085 && y>.225 && y<.635 ? index : null;
    }
}

sealed partial class Overlay
{
    bool watching, requested;
    void WatchClicks(bool enable)
    {
        if (enable==requested) return;
        requested=enable;
        if (enable) {
            watching=CardMouse.Listen(Handle);
            down=Game.MouseDown;
            tick.Interval=watching ? 35 : 10;
        } else {
            if (watching) CardMouse.Listen(IntPtr.Zero);
            watching=false;
            click=null;
            if (!Disposing) tick.Interval=35;
        }
    }

    void CardClick(Point point,long now)
    {
        if (editing || !scan || mode!="Live" || click!=null || data?["visible"]?.GetValue<bool>()!=true
            || lastGame.IsEmpty || Game.Foreground()!=lastGame) return;
        if (CardMouse.Slot(lastGame,point,SlotCount) is int slot) {
            click=slot;
            clickedAt=now;
            scanAt=now;
        }
    }
}
