// Draw iWM's app icon into an .iconset folder: a master pane on the left and two stack panes on
// the right, the same shape as the menu bar symbol. Drawn here because the SF Symbols licence
// does not allow symbols in app icons. make-app.sh turns the folder into iWM.icns with iconutil.
//
// Usage: swift scripts/make-icon.swift <out.iconset>
import AppKit

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write("usage: make-icon.swift <out.iconset>\n".data(using: .utf8)!)
    exit(2)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

/// Draws the icon on a 1024 × 1024 canvas, using Apple's macOS icon grid: an 824 × 824 rounded
/// square, inset 100 on each side.
func draw(in ctx: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Background: a dark blue gradient, lighter at the top.
    ctx.saveGState()
    ctx.addPath(tilePath)
    ctx.clip()
    let colors = [CGColor(srgbRed: 0.20, green: 0.30, blue: 0.52, alpha: 1),
                  CGColor(srgbRed: 0.08, green: 0.12, blue: 0.24, alpha: 1)] as CFArray
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: tile.maxY),
                           end: CGPoint(x: 512, y: tile.minY), options: [])
    ctx.restoreGState()

    // The screen: a rounded frame with the panes inside it.
    let screen = tile.insetBy(dx: 150, dy: 190)
    let stroke: CGFloat = 36
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
    ctx.setLineWidth(stroke)
    ctx.addPath(CGPath(roundedRect: screen, cornerWidth: 70, cornerHeight: 70, transform: nil))
    ctx.strokePath()

    let gap: CGFloat = 26
    let inner = screen.insetBy(dx: stroke / 2 + gap, dy: stroke / 2 + gap)
    let masterWidth = (inner.width - gap) * 0.5
    let master = CGRect(x: inner.minX, y: inner.minY, width: masterWidth, height: inner.height)
    let stackX = master.maxX + gap
    let stackWidth = inner.maxX - stackX
    let rowHeight = (inner.height - gap) / 2
    let stackTop = CGRect(x: stackX, y: inner.maxY - rowHeight, width: stackWidth, height: rowHeight)
    let stackBottom = CGRect(x: stackX, y: inner.minY, width: stackWidth, height: rowHeight)

    let radius: CGFloat = 26
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.addPath(CGPath(roundedRect: master, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.fillPath()
    ctx.setFillColor(CGColor(gray: 1, alpha: 0.6))
    for row in [stackTop, stackBottom] {
        ctx.addPath(CGPath(roundedRect: row, cornerWidth: radius, cornerHeight: radius, transform: nil))
    }
    ctx.fillPath()
}

/// Renders the icon at `pixels` × `pixels` and writes it as a PNG.
func write(pixels: Int, to url: URL) throws {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(in: ctx)
    let png = NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: url)
}

// iconutil expects these names: icon_<points>x<points>[@2x].png.
for points in [16, 32, 128, 256, 512] {
    try write(pixels: points, to: out.appendingPathComponent("icon_\(points)x\(points).png"))
    try write(pixels: points * 2, to: out.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
