// Regenerates icon/AppIcon.png (1024×1024 master).
// Run:  swift icon/make-icon.swift
import AppKit

let size: CGFloat = 1024
let image = NSImage(size: NSSize(width: size, height: size))
image.lockFocus()

let ctx = NSGraphicsContext.current!.cgContext

// Squircle background — soft sky blue, "air"
let bgRect = NSRect(x: 64, y: 64, width: size - 128, height: size - 128)
let bgPath = NSBezierPath(roundedRect: bgRect, xRadius: 200, yRadius: 200)
let bgGradient = NSGradient(
    starting: NSColor(calibratedRed: 0.36, green: 0.65, blue: 0.95, alpha: 1),
    ending: NSColor(calibratedRed: 0.18, green: 0.42, blue: 0.82, alpha: 1)
)!
bgGradient.draw(in: bgPath, angle: -90)

// Paper sheet with a folded corner
let paper = NSRect(x: 272, y: 200, width: 480, height: 624)
let fold: CGFloat = 120
let sheet = NSBezierPath()
sheet.move(to: NSPoint(x: paper.minX, y: paper.minY))
sheet.line(to: NSPoint(x: paper.maxX, y: paper.minY))
sheet.line(to: NSPoint(x: paper.maxX, y: paper.maxY - fold))
sheet.line(to: NSPoint(x: paper.maxX - fold, y: paper.maxY))
sheet.line(to: NSPoint(x: paper.minX, y: paper.maxY))
sheet.close()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 38,
              color: NSColor.black.withAlphaComponent(0.35).cgColor)
NSColor.white.setFill()
sheet.fill()
ctx.restoreGState()

// Fold triangle
let foldPath = NSBezierPath()
foldPath.move(to: NSPoint(x: paper.maxX - fold, y: paper.maxY))
foldPath.line(to: NSPoint(x: paper.maxX, y: paper.maxY - fold))
foldPath.line(to: NSPoint(x: paper.maxX - fold, y: paper.maxY - fold))
foldPath.close()
NSColor(calibratedRed: 0.78, green: 0.86, blue: 0.97, alpha: 1).setFill()
foldPath.fill()

// Text lines
NSColor(calibratedRed: 0.55, green: 0.68, blue: 0.88, alpha: 1).setFill()
let lineX = paper.minX + 64
var lineY = paper.maxY - fold - 76
let widths: [CGFloat] = [352, 300, 336, 240, 312, 180]
for w in widths {
    NSBezierPath(roundedRect: NSRect(x: lineX, y: lineY, width: w, height: 26),
                 xRadius: 13, yRadius: 13).fill()
    lineY -= 76
}

image.unlockFocus()

let tiff = image.tiffRepresentation!
let rep = NSBitmapImageRep(data: tiff)!
let png = rep.representation(using: .png, properties: [:])!
let out = URL(fileURLWithPath: "icon/AppIcon.png")
try! png.write(to: out)
print("wrote \(out.path)")
