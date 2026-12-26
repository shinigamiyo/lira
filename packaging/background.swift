// Render the fixed Finder background at both screen densities, without a window.
import AppKit

let output = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
let sky = NSGradient(starting:NSColor(srgbRed:0.80,green:0.91,blue:1,alpha:1),
                     ending:NSColor(srgbRed:0.98,green:0.99,blue:1,alpha:1))!
let frame = NSRect(x:0, y:0, width:640, height:368)

func line(_ string: String, top: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let attributes: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size,weight:weight),
                                                    .foregroundColor:color]
    let text=NSAttributedString(string:string, attributes:attributes)
    text.draw(at:NSPoint(x:((frame.width-text.size().width)/2).rounded(), y:frame.height-top-text.size().height))
}

for scale in 1...2 {
    let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:640*scale, pixelsHigh:368*scale,
        bitsPerSample:8, samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
        bytesPerRow:0,bitsPerPixel:0)!
    bitmap.size = frame.size
    NSGraphicsContext.saveGraphicsState()
    let context=NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.current=context
    sky.draw(in:frame, angle:-90)
    line("Установка Lira", top:25, size:27, weight:.bold, color:NSColor(srgbRed:0.03,green:0.08,blue:0.14,alpha:1))
    line("Перетащите Lira в папку «Программы»", top:63, size:16, weight:.medium,
        color:NSColor(srgbRed:0.15,green:0.26,blue:0.37,alpha:1))
    let blue=NSColor(srgbRed:0.06,green:0.44,blue:0.83,alpha:1)
    let arrow = NSBezierPath()
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.lineWidth = 3.5
    arrow.move(to:NSPoint(x:290,y:201))
    arrow.line(to:NSPoint(x:350,y:201))
    arrow.move(to:NSPoint(x:336,y:215))
    arrow.line(to:NSPoint(x:350,y:201))
    arrow.line(to:NSPoint(x:336,y:187))
    blue.setStroke()
    arrow.stroke()
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "install.png" : "install@2x.png"
    try bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name))
}
