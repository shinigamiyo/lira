// Render the fixed Finder background at both screen densities, without a window.
import AppKit

let output = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
let coast = NSImage(contentsOfFile:"AppArt/Meadow.png")!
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
    context.imageInterpolation = .high
    coast.draw(in:frame)
    line("Установка Lira", top:25, size:27, weight:.bold, color:NSColor(srgbRed:0.03,green:0.08,blue:0.14,alpha:1))
    line("Перетащи Lira в папку «Программы»", top:63, size:16, weight:.medium,
        color:NSColor(srgbRed:0.15,green:0.26,blue:0.37,alpha:1))
    let blue=NSColor(srgbRed:0.06,green:0.44,blue:0.83,alpha:1)
    let arrow = ["          #    ","           #   ","            #  ","             # ",
                 "# # ###########","             # ","            #  ","           #   ","          #    "]
    for (row,pixels) in arrow.enumerated() {
        for (col,pixel) in pixels.enumerated() where pixel=="#" {
            blue.withAlphaComponent(col == 0 ? 0.26 : col == 2 ? 0.57 : 1).setFill()
            NSRect(x:290+4*col, y:216-4*row, width:4, height:4).fill()
        }
    }
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    let name = scale == 1 ? "install.png" : "install@2x.png"
    try bitmap.representation(using:.png,properties:[:])!.write(to:output.appendingPathComponent(name))
}
