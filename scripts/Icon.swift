import AppKit

// All variants share a folded A and the four-point spark at the end of its crossbar.
let dir = URL(fileURLWithPath:CommandLine.arguments[1])
func color(_ rgb:Int) -> NSColor {
    NSColor(srgbRed:CGFloat(rgb >> 16)/255, green:CGFloat((rgb>>8)&255)/255, blue:CGFloat(rgb&255)/255, alpha:1)
}
func render(_ pixels:Int,_ icon:Bool=false,_ template:Bool=false) throws -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
    defer { NSGraphicsContext.restoreGraphicsState() }
    let c = NSGraphicsContext.current!.cgContext
    let scale = CGFloat(pixels)/1000
    c.translateBy(x:0,y:CGFloat(pixels))
    c.scaleBy(x:scale,y:-scale)
    func fill(_ p:NSBezierPath,_ colors:[Int],_ angle:CGFloat) {
        if template { NSColor.black.setFill(); p.fill(); return }
        NSGradient(colors:colors.map(color))!.draw(in:p,angle:angle)
    }
    func polygon(_ coords:[CGFloat]) -> NSBezierPath {
        let p=NSBezierPath()
        p.move(to:.init(x:coords[0],y:coords[1]))
        for i in stride(from:2,to:coords.count,by:2) { p.line(to:.init(x:coords[i],y:coords[i+1])) }
        p.close()
        return p
    }
    if icon {
        let bg = NSBezierPath(roundedRect:NSRect(x:78,y:78,width:844,height:844),xRadius:193,yRadius:193)
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-12),blur:22*scale,color:NSColor.black.withAlphaComponent(0.35).cgColor)
        fill(bg,[0x284b71,0x17173d,0x100f29,0x38206a],55)
        c.restoreGState()
        c.saveGState()
        bg.addClip()
        NSGradient(starting:color(0x20c8ca).withAlphaComponent(0.32),ending:.clear)!.draw(fromCenter:NSPoint(x:310,y:150),radius:0,toCenter:NSPoint(x:310,y:150),radius:565,options:[])
        NSGradient(starting:color(0x9253ff).withAlphaComponent(0.38),ending:.clear)!.draw(fromCenter:NSPoint(x:795,y:774),radius:0,toCenter:NSPoint(x:795,y:774),radius:455,options:[])
        NSColor.white.withAlphaComponent(0.20).setStroke()
        bg.lineWidth=9; bg.stroke()
        c.restoreGState()
        c.translateBy(x:156,y:157)
        c.scaleBy(x:0.70,y:0.70)
    }
    fill(polygon([405,125,552,125,902,912,689,912,460,359]),[0x96dfff,0x787aff,0xcd84ff],72)
    fill(polygon([14,912,372,159,405,125,552,125,337,647,208,912]),[0xe0fff7,0x60f5d4,0x1dcbd8],105)
    fill(polygon([405,125,552,125,464,338,372,159]),[0xe0fff7,0x8effed],96)
    fill(polygon([14,912,339,619,772,493,441,730,208,912]),[0x19aecf,0x61ffdd,0xeaffff],-25)
    let star=NSBezierPath()
    star.move(to:.init(x:822,y:36))
    star.curve(to:.init(x:998,y:238),controlPoint1:.init(x:847,y:176),controlPoint2:.init(x:868,y:199))
    star.curve(to:.init(x:822,y:440),controlPoint1:.init(x:868,y:277),controlPoint2:.init(x:847,y:300))
    star.curve(to:.init(x:646,y:238),controlPoint1:.init(x:797,y:300),controlPoint2:.init(x:776,y:277))
    star.curve(to:.init(x:822,y:36),controlPoint1:.init(x:776,y:199),controlPoint2:.init(x:797,y:176))
    fill(star,[0xfff9dc,0xffcc6c],85)
    return bitmap.representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let file = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try render(size*scale,true).write(to:dir.appendingPathComponent(file))
    }
}
if CommandLine.arguments.contains("--assets") {
    let assets = URL(fileURLWithPath:"Sources/MayhemCore/Resources")
    try render(256).write(to:assets.appendingPathComponent("ARAMuseMark.png"))
    try render(128,false,true).write(to:assets.appendingPathComponent("ARAMuseMenu.png"))
    try render(512,true).write(to:URL(fileURLWithPath:"docs/icon.png"))
}
