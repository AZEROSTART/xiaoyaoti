import AppKit

let folder = "Drawer/Assets.xcassets/"
try! FileManager.default.createDirectory(
  atPath: folder + "AppIcon.appiconset", withIntermediateDirectories: true)
let meta = #""info":{"author":"xcode","version":1}"#
try! ("{" + meta + "}").write(toFile: folder + "Contents.json", atomically: true, encoding: .utf8)
try!
  ("{" + meta
  + #","images":[{"filename":"Icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}]}"#)
  .write(toFile: folder + "AppIcon.appiconset/Contents.json", atomically: true, encoding: .utf8)
func color(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
    blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func draw(_ icon: Bool) {
  let img = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: img)
  func rect(
    _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ a: Int, _ b: Int,
    _ shadow: CGFloat = 0
  ) {
    NSGraphicsContext.saveGraphicsState()
    let p = NSBezierPath(
      roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    if shadow > 0 {
      let s = NSShadow()
      s.shadowColor = color(0x064d42).withAlphaComponent(0.26)
      s.shadowBlurRadius = shadow
      s.shadowOffset = CGSize(width: 0, height: -shadow * 0.65)
      s.set()
      color(b).setFill()
      p.fill()
    }
    NSGradient(starting: color(a), ending: color(b))!.draw(in: p, angle: -78)
    NSGraphicsContext.restoreGraphicsState()
  }
  if icon { rect(0, 0, 1024, 1024, 0, 0xe3f9e8, 0x88d9c6) }
  let c = NSGraphicsContext.current!.cgContext
  c.translateBy(x: 512, y: 495)
  c.rotate(by: 0.09)
  c.translateBy(x: -512, y: -495)
  rect(318, 627, 385, 248, 79, 0x59caba, 0x086b60, 24)
  rect(381, 628, 260, 179, 34, 0x086f62, 0xbcf0dd)
  rect(399, 648, 224, 145, 24, 0xc7f1e1, 0xa8dfcf)
  rect(121, 160, 782, 535, 117, 0xf6edcf, 0xb3ac90, 58)
  rect(121, 195, 782, 489, 108, 0xfffdf4, 0xe6dabe)
  rect(139, 215, 745, 453, 96, 0xfffefa, 0xfff1d9)
  rect(98, 534, 828, 206, 95, 0x6ae0c2, 0x087467, 23)
  rect(98, 523, 828, 166, 70, 0x34baa3, 0x098376)
  rect(411, 502, 202, 104, 35, 0xffea92, 0xdb852d, 16)
  rect(425, 523, 174, 75, 25, 0xffefaa, 0xffba50)
  rect(469, 247, 86, 216, 26, 0x38c9ab, 0x09796d, 12)
  rect(406, 312, 212, 86, 26, 0x32b69e, 0x0a8978)
  if !icon {
    c.translateBy(x: 803, y: 173)
    c.rotate(by: -0.65)
    rect(-145, -62, 290, 124, 62, 0xfffcf7, 0xd5d8cd, 29)
    rect(-145, -62, 156, 124, 62, 0xffca73, 0xee8836)
    rect(-74, -62, 85, 124, 2, 0xffc06b, 0xee8836)
    rect(-102, 20, 83, 13, 6, 0xffdfac, 0xffdc94)
  }
  try! img.representation(using: .png, properties: [:])!.write(
    to: URL(fileURLWithPath: icon ? folder + "AppIcon.appiconset/Icon.png" : folder + "FamilyKit.imageset/Kit.png"))
}
draw(false)
draw(true)
