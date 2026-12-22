import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let c = NSGraphicsContext.current!.cgContext
        c.scaleBy(x: CGFloat(pixels)/1024, y: CGFloat(pixels)/1024)
        let base = NSBezierPath(roundedRect: NSRect(x: 80,y: 80,width: 864,height: 864), xRadius: 192, yRadius: 192)
        let dark = NSColor(srgbRed: 0.035,green: 0.07,blue: 0.15,alpha: 1)
        let teal = NSColor(srgbRed: 0.36,green: 0.94,blue: 0.81,alpha: 1)
        let sky = NSColor(srgbRed: 0.07,green: 0.26,blue: 0.32,alpha: 1)
        NSGradient(starting: sky, ending: dark)!.draw(in: base, angle: -65)
        let symbol = NSImage(systemSymbolName: "mountain.2.fill", accessibilityDescription: nil)!
        let cfg = NSImage.SymbolConfiguration(paletteColors: [teal])
        symbol.withSymbolConfiguration(cfg)!.draw(in: NSRect(x: 182,y: 306,width: 660,height: 412))
        NSGraphicsContext.restoreGraphicsState()
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(filename))
    }
}
