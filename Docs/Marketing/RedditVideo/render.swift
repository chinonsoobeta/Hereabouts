// Hereabouts Reddit ad: draws every frame with Core Graphics and writes H.264, then synthesizes the soundtrack.
// Run from the repository root (or set HEREABOUTS_REPO); RECORDING is the simulator recording of testPreviewTour.
//   ./render video <out.mp4>              all frames, video only
//   ./render stills <t,t,...> <out.jpg>   a contact sheet of chosen moments
//   ./render audio <out.m4a>              the soundtrack
import AVFoundation
import AppKit
import CoreText

typealias F = CGFloat
let W: F = 1080, H: F = 1350
let FPS: Int32 = 30
let DURATION = 55.0
let ENV = ProcessInfo.processInfo.environment
let ROOT = ENV["HEREABOUTS_REPO"] ?? FileManager.default.currentDirectoryPath
let RECORDING = ENV["RECORDING"] ?? "raw.mov"

// MARK: colour

func col(_ hex: UInt32, _ a: F = 1) -> CGColor {
    CGColor(srgbRed: F((hex >> 16) & 255) / 255, green: F((hex >> 8) & 255) / 255, blue: F(hex & 255) / 255, alpha: a)
}
let PAPER: UInt32 = 0xF6F1E9, INK: UInt32 = 0x241B3D, PURPLE: UInt32 = 0x5B3DB8, PENCIL: UInt32 = 0x655C7A
let LEADER: UInt32 = 0xB4A9C7, HILITE: UInt32 = 0xE6DBF7, MARIGOLD: UInt32 = 0xF4A63A, SHEET: UInt32 = 0xFFFFFF, RULE: UInt32 = 0xD9D0E6

// MARK: time

func clamp(_ x: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { min(hi, max(lo, x)) }
func p(_ t: Double, _ t0: Double, _ d: Double) -> Double { clamp((t - t0) / d) }
func eOut(_ x: Double) -> Double { 1 - pow(1 - x, 3) }
func eIn(_ x: Double) -> Double { x * x * x }
func eIO(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
func eBack(_ x: Double) -> Double { let c1 = 1.4, c3 = c1 + 1; return 1 + c3 * pow(x - 1, 3) + c1 * pow(x - 1, 2) }
func mix(_ a: F, _ b: F, _ t: Double) -> F { a + (b - a) * F(t) }
/// 0 before t0, rises over fin, falls from t1 over fout.
func win(_ t: Double, _ t0: Double, _ t1: Double, _ fin: Double = 0.3, _ fout: Double = 0.3) -> F {
    F(min(eOut(p(t, t0, fin)), 1 - eIn(p(t, t1, fout))))
}

// MARK: fonts

for f in ["AtkinsonHyperlegible-Regular.ttf", "AtkinsonHyperlegible-Bold.ttf", "Fraunces[SOFT,WONK,opsz,wght].ttf", "Fraunces-Italic[SOFT,WONK,opsz,wght].ttf"] {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: ROOT + "/Localiser/Design/Fonts/" + f) as CFURL, .process, nil)
}
var fontCache: [String: CTFont] = [:]
func fraunces(_ size: F, _ weight: F = 500, italic: Bool = false) -> CTFont {
    let key = "f\(size)-\(weight)-\(italic)"
    if let f = fontCache[key] { return f }
    let base = CTFontCreateWithName((italic ? "Fraunces-Italic" : "Fraunces-Regular") as CFString, size, nil)
    let axes: [NSNumber: NSNumber] = [NSNumber(value: 2003265652): NSNumber(value: Double(weight)),
                                      NSNumber(value: 1869640570): NSNumber(value: Double(min(144, max(9, size * 0.45))))]
    let desc = CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute as String: axes] as CFDictionary)
    let f = CTFontCreateCopyWithAttributes(base, size, nil, desc)
    fontCache[key] = f
    return f
}
func atk(_ size: F, bold: Bool = false) -> CTFont {
    let key = "a\(size)-\(bold)"
    if let f = fontCache[key] { return f }
    let f = CTFontCreateWithName((bold ? "AtkinsonHyperlegible-Bold" : "AtkinsonHyperlegible-Regular") as CFString, size, nil)
    fontCache[key] = f
    return f
}

// MARK: text

func line(_ s: String, _ font: CTFont, _ color: CGColor, kern: F = 0) -> CTLine {
    let a = NSAttributedString(string: s, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        NSAttributedString.Key(kCTKernAttributeName as String): kern])
    return CTLineCreateWithAttributedString(a)
}
func width(_ l: CTLine) -> F { F(CTLineGetTypographicBounds(l, nil, nil, nil)) }
enum Align { case left, center, right }
/// Draws a line with its baseline at (x, y); rotation and scale are about that point. `reveal` wipes it on from the left.
func draw(_ ctx: CGContext, _ l: CTLine, _ x: F, _ y: F, align: Align = .left, alpha: F = 1, reveal: Double = 1, rot: F = 0, scale: F = 1) {
    if alpha <= 0.001 || reveal <= 0 { return }
    let w = width(l)
    let x0: F = align == .left ? 0 : (align == .center ? -w / 2 : -w)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: x, y: y)
    ctx.rotate(by: rot * .pi / 180)
    ctx.scaleBy(x: scale, y: scale)
    if reveal < 1 { ctx.clip(to: CGRect(x: x0 - 30, y: -500, width: (w + 60) * F(reveal), height: 1000)) }
    ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = CGPoint(x: x0, y: 0)
    CTLineDraw(l, ctx)
    ctx.restoreGState()
}
/// A heading line that shrinks to fit `maxW`.
func fitLine(_ s: String, size: F, maxW: F, italic: Bool = false, color: UInt32 = INK, weight: F = 500) -> CTLine {
    var sz = size
    var l = line(s, fraunces(sz, weight, italic: italic), col(color))
    while width(l) > maxW && sz > 20 { sz -= 2; l = line(s, fraunces(sz, weight, italic: italic), col(color)) }
    return l
}

// MARK: images

func drawImage(_ ctx: CGContext, _ img: CGImage, _ r: CGRect, alpha: F = 1) {
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: r.minX, y: r.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.draw(img, in: CGRect(origin: .zero, size: r.size))
    ctx.restoreGState()
}
func loadImage(_ path: String) -> CGImage {
    let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(src, 0, nil)!
}
func rasterize(_ image: NSImage, _ w: Int, _ h: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    image.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}

struct RNG { var s: UInt64; mutating func next() -> Double { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53) } }

/// Paper: the app's paper colour, a faint dot grid like a notebook page, fine grain and a soft vignette.
func makePaper() -> CGImage {
    let w = Int(W), h = Int(H)
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(col(PAPER)); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
    ctx.setFillColor(col(RULE, 0.75))
    for y in stride(from: F(27), to: H, by: 54) { for x in stride(from: F(27), to: W, by: 54) { ctx.fillEllipse(in: CGRect(x: x - 1.7, y: y - 1.7, width: 3.4, height: 3.4)) } }
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [col(INK, 0), col(INK, 0.07)] as CFArray, locations: [0.55, 1])!
    ctx.drawRadialGradient(g, startCenter: CGPoint(x: W / 2, y: H / 2), startRadius: 0, endCenter: CGPoint(x: W / 2, y: H / 2), endRadius: hypot(W, H) / 2, options: [])
    let data = ctx.data!.assumingMemoryBound(to: UInt8.self)
    var rng = RNG(s: 7)
    for i in 0..<(w * h) {
        let n = Int((rng.next() - 0.5) * 9)
        for c in 0..<3 { let v = Int(data[i * 4 + c]) + n; data[i * 4 + c] = UInt8(max(0, min(255, v))) }
    }
    return ctx.makeImage()!
}

/// White with sparse soft specks: stamps are clipped to it so they read as inked, not printed.
func makeGrain() -> CGImage {
    let w = 400, h = 400
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.setFillColor(gray: 1, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
    var rng = RNG(s: 42)
    for _ in 0..<520 {
        let r = F(0.6 + rng.next() * 1.6)
        ctx.setFillColor(gray: F(0.15 + rng.next() * 0.5), alpha: 1)
        ctx.fillEllipse(in: CGRect(x: F(rng.next()) * F(w), y: F(rng.next()) * F(h), width: r, height: r))
    }
    return ctx.makeImage()!
}

// MARK: shapes

/// Draws `body` as one layer at `alpha`, so alpha set inside it multiplies instead of replacing.
func layer(_ ctx: CGContext, _ alpha: F, _ body: () -> Void) {
    if alpha <= 0.001 { return }
    ctx.saveGState(); ctx.setAlpha(alpha); ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    body()
    ctx.endTransparencyLayer(); ctx.restoreGState()
}
func rounded(_ r: CGRect, _ radius: F) -> CGPath { CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2), cornerHeight: min(radius, r.height / 2), transform: nil) }

let grain = makeGrain()

func stampSize(_ text: String, _ size: F) -> CGSize {
    let kern = size * 0.14
    let tw = width(line(text.uppercased(), atk(size, bold: true), col(INK), kern: kern)) - kern
    return CGSize(width: tw + size * 1.64 + size * 0.4, height: size * 1.18 + size * 0.9 + size * 0.4)
}
/// The app's Stamp: bold uppercase label, tracked, inside a double rounded border, tilted.
func stamp(_ ctx: CGContext, _ text: String, _ c: CGPoint, size: F, color: UInt32 = PURPLE, rot: F = -3, scale: F = 1, alpha: F = 1, fill: CGColor? = nil) {
    if alpha <= 0.001 || scale <= 0.001 { return }
    let kern = size * 0.14
    let font = atk(size, bold: true)
    let l = line(text.uppercased(), font, col(color), kern: kern)
    let tw = width(l) - kern
    let iw = tw + size * 1.64, ih = size * 1.18 + size * 0.9
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: c.x, y: c.y)
    ctx.rotate(by: rot * .pi / 180)
    ctx.scaleBy(x: scale, y: scale)
    let inner = CGRect(x: -iw / 2, y: -ih / 2, width: iw, height: ih)
    let outer = inner.insetBy(dx: -size * 0.2, dy: -size * 0.2)
    if let fill { ctx.setFillColor(fill); ctx.addPath(rounded(outer.insetBy(dx: -size * 0.12, dy: -size * 0.12), size * 0.45)); ctx.fillPath() }
    ctx.clip(to: outer.insetBy(dx: -size, dy: -size), mask: grain)
    ctx.setStrokeColor(col(color))
    ctx.setLineWidth(size * 0.136); ctx.addPath(rounded(inner, size * 0.27)); ctx.strokePath()
    ctx.setLineWidth(size * 0.09); ctx.addPath(rounded(outer, size * 0.36)); ctx.strokePath()
    let cap = CTFontGetCapHeight(font)
    ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = CGPoint(x: -tw / 2, y: -cap / 2)
    CTLineDraw(l, ctx)
    ctx.restoreGState()
}
/// A stamp hitting the page: it falls from above (bigger), lands, and settles.
func slam(_ t: Double, _ t0: Double) -> (scale: F, alpha: F) {
    if t < t0 { return (0, 0) }
    let a = p(t, t0, 0.13)
    if a < 1 { return (mix(1.85, 1.0, eIn(a)), F(min(1, a * 2.5))) }
    let b = p(t, t0 + 0.13, 0.25)
    return (1 + 0.04 * F(sin(b * .pi) * (1 - b)), 1)
}

/// The icon's marigold loop, drawn by hand: one and a bit turns, wobbling, ending just outside where it started.
func drawLoop(_ ctx: CGContext, _ c: CGPoint, rx: F, ry: F, rot: F = -4, lineWidth: F, progress: Double, alpha: F = 1, seed: Double = 1) {
    if progress <= 0 || alpha <= 0.001 { return }
    let n = 220
    let th0 = -2.2
    let last = Int(Double(n) * progress)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: c.x, y: c.y)
    ctx.rotate(by: rot * .pi / 180)
    let path = CGMutablePath()
    for i in 0...max(1, last) {
        let u = Double(i) / Double(n)
        let th = th0 + u * 2 * .pi * 1.1
        let wob = 1 + 0.03 * sin(2 * th + seed) + 0.018 * sin(3 * th + seed * 1.7) + 0.07 * u
        let pt = CGPoint(x: rx * F(cos(th) * wob), y: ry * F(sin(th) * wob))
        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
    }
    ctx.addPath(path)
    ctx.setStrokeColor(col(MARIGOLD))
    ctx.setLineWidth(lineWidth); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.strokePath()
    ctx.restoreGState()
}

/// The HERE. stamp from the icon, in icon units (the icon is 1024 across), with its loop behind.
func drawHere(_ ctx: CGContext, _ c: CGPoint, scale: F, loop: Double, stampScale: F = 1, stampAlpha: F = 1, alpha: F = 1) {
    layer(ctx, alpha) {
    ctx.saveGState()
    ctx.translateBy(x: c.x, y: c.y)
    ctx.scaleBy(x: scale, y: scale)
    drawLoop(ctx, CGPoint(x: 10, y: 0), rx: 418, ry: 282, rot: -5, lineWidth: 36, progress: loop, seed: 2.3)
    if stampAlpha > 0.001 {
        ctx.saveGState()
        ctx.setAlpha(stampAlpha)
        ctx.rotate(by: -8 * .pi / 180)
        ctx.scaleBy(x: stampScale, y: stampScale)
        let outer = CGRect(x: -362, y: -152, width: 724, height: 304)
        ctx.setFillColor(col(PAPER)); ctx.addPath(rounded(outer, 48)); ctx.fillPath()
        ctx.setStrokeColor(col(PURPLE))
        ctx.setLineWidth(34); ctx.addPath(rounded(outer, 48)); ctx.strokePath()
        ctx.setLineWidth(11); ctx.addPath(rounded(outer.insetBy(dx: 42, dy: 41), 20)); ctx.strokePath()
        let font = atk(196, bold: true)
        let l = line("HERE", font, col(PURPLE), kern: 4)
        let w = width(l) - 4
        let total = w + 12 + 46
        let x0 = -total / 2
        let cap = CTFontGetCapHeight(font)
        ctx.setFillColor(col(MARIGOLD))
        ctx.fillEllipse(in: CGRect(x: x0 + w + 12, y: cap / 2 - 46, width: 46, height: 46))
        ctx.saveGState(); ctx.scaleBy(x: 1, y: -1); ctx.textPosition = CGPoint(x: x0, y: -cap / 2); CTLineDraw(l, ctx); ctx.restoreGState()
        ctx.restoreGState()
    }
    ctx.restoreGState()
    }
}

func highlight(_ ctx: CGContext, _ r: CGRect, _ progress: Double, alpha: F = 1) {
    if progress <= 0 { return }
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: r.minX, y: r.midY)
    ctx.rotate(by: -1.2 * .pi / 180)
    ctx.setFillColor(col(MARIGOLD, 0.42))
    ctx.addPath(rounded(CGRect(x: 0, y: -r.height / 2, width: r.width * F(eOut(progress)), height: r.height), 10))
    ctx.fillPath()
    ctx.restoreGState()
}

/// A paper strip with a soft shadow, for a line of text over the phone.
func plate(_ ctx: CGContext, _ text: String, y: F, alpha: F, size: F = 36) {
    if alpha <= 0.001 { return }
    let l = line(text, atk(size, bold: true), col(INK))
    let w = width(l) + 72
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: 0, y: (1 - alpha) * 24)
    let r = CGRect(x: W / 2 - w / 2, y: y - size * 1.15, width: w, height: size * 2.1)
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: col(INK, 0.22))
    ctx.setFillColor(col(SHEET)); ctx.addPath(rounded(r, r.height / 2)); ctx.fillPath()
    ctx.restoreGState()
    draw(ctx, l, W / 2, y + size * 0.35 + (1 - alpha) * 24, align: .center, alpha: alpha)
}

// MARK: the phone

let SRC_W: F = 1320, SRC_H: F = 2868
struct Pose { var fx: F, fy: F, x: F, y: F, s: F, r: F }
func mixPose(_ a: Pose, _ b: Pose, _ t: Double) -> Pose {
    Pose(fx: mix(a.fx, b.fx, t), fy: mix(a.fy, b.fy, t), x: mix(a.x, b.x, t), y: mix(a.y, b.y, t), s: mix(a.s, b.s, t), r: mix(a.r, b.r, t))
}
func P(_ fx: F, _ fy: F, _ x: F, _ y: F, _ s: F, _ r: F = 0) -> Pose { Pose(fx: fx, fy: fy, x: x, y: y, s: s, r: r) }
/// Keyframes: the phone eases between each pair.
let phoneKeys: [(Double, Pose)] = [
    (13.85, P(660, 1100, 540, 2300, 0.5, 8)), (14.65, P(660, 1100, 540, 900, 0.5)), (15.3, P(660, 1100, 540, 900, 0.5)),
    (16.2, P(640, 1640, 540, 840, 0.86)), (17.5, P(640, 1640, 540, 840, 0.86)), (18.3, P(660, 1380, 540, 860, 0.66)),
    (18.95, P(660, 700, 540, 690, 0.5)), (19.8, P(660, 700, 540, 690, 0.5)), (20.6, P(660, 430, 540, 640, 0.76)),
    (23.6, P(660, 430, 540, 640, 0.76)), (24.4, P(700, 585, 540, 700, 0.9)),
    (26.6, P(700, 585, 540, 700, 0.9)), (27.25, P(660, 680, 540, 690, 0.5)), (27.5, P(660, 680, 540, 690, 0.5)),
    (28.2, P(660, 690, 540, 660, 0.74)), (28.7, P(660, 690, 540, 660, 0.74)), (29.4, P(660, 680, 540, 690, 0.5)),
    (32.3, P(660, 680, 540, 690, 0.5)),
    (33.1, P(640, 1340, 540, 830, 0.85)), (34.6, P(640, 1340, 540, 830, 0.85)), (35.15, P(640, 1340, 540, 2500, 0.85, -6)),
    (39.85, P(660, 1100, 540, 2300, 0.55, 6)), (40.6, P(660, 1100, 540, 900, 0.55)), (41.0, P(660, 1100, 540, 900, 0.55)),
    (43.3, P(660, 1900, 540, 860, 0.62)), (43.75, P(660, 1900, 540, 860, 0.62)), (44.25, P(660, 1900, 540, 2500, 0.62, -5)),
]
func phonePose(_ t: Double) -> Pose? {
    if t < phoneKeys[0].0 || t > phoneKeys.last!.0 { return nil }
    if t > 35.15 && t < 39.85 { return nil }
    for i in 0..<(phoneKeys.count - 1) where t >= phoneKeys[i].0 && t <= phoneKeys[i + 1].0 {
        let (t0, a) = phoneKeys[i], (t1, b) = phoneKeys[i + 1]
        return mixPose(a, b, eIO((t - t0) / (t1 - t0)))
    }
    return nil
}
/// Which moment of the app recording the phone shows; the second value crossfades over the first.
func footage(_ t: Double) -> (Double, (Double, F)?) {
    if t < 18.8 { return (24.6, nil) }
    if t < 19.1 { return (24.6, (3.6, F(eIO(p(t, 18.8, 0.3))))) }
    if t < 26.7 { return (min(7.95, 3.6 + (t - 19.1)), nil) }
    if t < 27.0 { return (7.95, (30.9, F(eIO(p(t, 26.7, 0.3))))) }
    if t < 28.9 { return (30.9, nil) }
    if t < 30.1 { return (min(33.8, 32.6 + (t - 28.9)), nil) }
    if t < 39.0 { return (34.6, nil) }
    return (42.6, nil)
}

let raw = AVURLAsset(url: URL(fileURLWithPath: RECORDING))
let gen: AVAssetImageGenerator = {
    let g = AVAssetImageGenerator(asset: raw)
    g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 60); g.requestedTimeToleranceAfter = .zero
    g.appliesPreferredTrackTransform = true
    return g
}()
var frameCache: [Int: CGImage] = [:]
func srcFrame(_ s: Double) -> CGImage {
    let k = Int((s * 30).rounded())
    if let f = frameCache[k] { return f }
    if frameCache.count > 8 { frameCache.removeAll() }
    let f = try! gen.copyCGImage(at: CMTime(value: Int64(k), timescale: 30), actualTime: nil)
    frameCache[k] = f
    return f
}

func phoneTransform(_ ctx: CGContext, _ pose: Pose) {
    ctx.translateBy(x: pose.x, y: pose.y)
    ctx.rotate(by: pose.r * .pi / 180)
    ctx.scaleBy(x: pose.s, y: pose.s)
    ctx.translateBy(x: -pose.fx, y: -pose.fy)
}
func drawPhone(_ ctx: CGContext, _ t: Double, _ pose: Pose, overlay: (CGContext) -> Void) {
    let (a, b) = footage(t)
    ctx.saveGState()
    phoneTransform(ctx, pose)
    let bz: F = 44
    let body = CGRect(x: -bz, y: -bz, width: SRC_W + 2 * bz, height: SRC_H + 2 * bz)
    ctx.setFillColor(col(0x2A2433))
    for (y, h) in [(F(430), F(120)), (F(620), F(220))] { ctx.addPath(rounded(CGRect(x: -bz - 10, y: y, width: 20, height: h), 8)); ctx.fillPath() }
    ctx.addPath(rounded(CGRect(x: SRC_W + bz - 10, y: 700, width: 20, height: 300), 8)); ctx.fillPath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -40 * pose.s * 2), blur: 90 * pose.s * 2, color: col(INK, 0.32))
    ctx.setFillColor(col(0x1E1A26)); ctx.addPath(rounded(body, 214)); ctx.fillPath()
    ctx.restoreGState()
    ctx.setStrokeColor(col(0xFFFFFF, 0.16)); ctx.setLineWidth(5); ctx.addPath(rounded(body.insetBy(dx: 3, dy: 3), 211)); ctx.strokePath()
    let screen = CGRect(x: 0, y: 0, width: SRC_W, height: SRC_H)
    ctx.addPath(rounded(screen, 172)); ctx.clip()
    drawImage(ctx, srcFrame(a), screen)
    if let (bt, m) = b { drawImage(ctx, srcFrame(bt), screen, alpha: m) }
    overlay(ctx)
    ctx.restoreGState()
}
func onPhone(_ pose: Pose, _ x: F, _ y: F) -> CGPoint {
    let dx = (x - pose.fx) * pose.s, dy = (y - pose.fy) * pose.s
    let r = pose.r * .pi / 180
    return CGPoint(x: pose.x + dx * cos(r) - dy * sin(r), y: pose.y + dx * sin(r) + dy * cos(r))
}

// MARK: scenes

/// 0–5.4: the questions everyone asks, then the turn.
func hook(_ ctx: CGContext, _ t: Double) {
    if t > 5.6 { return }
    let qs: [(String, Double, F, F)] = [("Where's the spare key?", 0.02, 450, -2.2), ("Who has my drill?", 0.82, 605, 1.6),
                                        ("Which box are the coats in?", 1.62, 760, -1.2), ("Did I pack the charger?", 2.42, 915, 2.0)]
    let out = p(t, 3.35, 0.5)
    for (i, (s, t0, y, r)) in qs.enumerated() {
        let l = fitLine(s, size: 76, maxW: 900)
        let o = eIn(p(t, 3.35 + Double(i) * 0.05, 0.42))
        let a = F(eOut(p(t, t0, 0.25))) * F(1 - o)
        draw(ctx, l, 96, y - F(o) * 60 + (1 - F(eOut(p(t, t0, 0.4)))) * 10, alpha: a, reveal: eOut(p(t, t0, 0.5)), rot: r)
    }
    _ = out
    let a1 = line("You put it somewhere sensible.", fraunces(62, 450, italic: true), col(INK))
    let a2 = line("Then you forgot where.", fraunces(62, 450, italic: true), col(PURPLE))
    let fade = 1 - F(eIn(p(t, 5.25, 0.3)))
    draw(ctx, a1, W / 2, 640, align: .center, alpha: F(eOut(p(t, 3.85, 0.3))) * fade, reveal: eOut(p(t, 3.85, 0.6)))
    draw(ctx, a2, W / 2, 735, align: .center, alpha: F(eOut(p(t, 4.5, 0.3))) * fade, reveal: eOut(p(t, 4.5, 0.55)))
}

let WATERMARK = CGPoint(x: 968, y: 116), WATERMARK_SCALE: F = 0.15
/// 5.6–9: HERE. lands, the loop draws, the name rises; then the stamp flies to the corner.
func reveal(_ ctx: CGContext, _ t: Double) {
    if t < 5.6 || t > 9.05 { return }
    let s = slam(t, 5.75)
    let fly = eIO(p(t, 8.45, 0.55))
    let c = CGPoint(x: mix(540, WATERMARK.x, fly), y: mix(540, WATERMARK.y, fly))
    drawHere(ctx, c, scale: mix(0.82, WATERMARK_SCALE, fly), loop: eIO(p(t, 5.95, 0.62)), stampScale: s.scale, stampAlpha: s.alpha)
    let a = win(t, 6.55, 8.3, 0.45, 0.3)
    let rise = (1 - F(eOut(p(t, 6.55, 0.5)))) * 30
    draw(ctx, line("Hereabouts", fraunces(120, 520), col(INK)), W / 2, 960 + rise, align: .center, alpha: a)
    draw(ctx, line("remembers where you put things.", atk(44), col(PENCIL)), W / 2, 1040 + rise * 1.4, align: .center, alpha: win(t, 6.85, 8.3, 0.45, 0.3))
}

struct Header { let stamp: String; let t0: Double; let t1: Double; let lines: [(String, Double)] }
let headers = [
    Header(stamp: "Say it", t0: 9.05, t1: 18.85, lines: [("Just say where you put it.", 9.2), ("It fills in the rest.", 14.3)]),
    Header(stamp: "Find it", t0: 19.0, t1: 26.85, lines: [("Type a word. Get the place.", 19.15)]),
    Header(stamp: "Lend it", t0: 27.0, t1: 34.9, lines: [("Remember who has it.", 27.15), ("And when to ask for it back.", 32.2)]),
    Header(stamp: "Places", t0: 35.15, t1: 39.85, lines: [("Every room, shelf and box.", 35.3)]),
    Header(stamp: "Pack it", t0: 40.0, t1: 43.9, lines: [("Packing lists sorted by place.", 40.15)]),
]
func header(_ ctx: CGContext, _ t: Double) {
    for h in headers where t >= h.t0 - 0.01 && t <= h.t1 + 0.35 {
        let out = 1 - F(eIn(p(t, h.t1, 0.3)))
        let s = slam(t, h.t0)
        let sz = stampSize(h.stamp, 30)
        stamp(ctx, h.stamp, CGPoint(x: 96 + sz.width / 2, y: 120), size: 30, color: PURPLE, rot: -3, scale: s.scale, alpha: s.alpha * out)
        for (i, (text, t0)) in h.lines.enumerated() {
            let next = i + 1 < h.lines.count ? h.lines[i + 1].1 : 999
            let a = F(eOut(p(t, t0, 0.3))) * (1 - F(eIn(p(t, next - 0.25, 0.25)))) * out
            let dy = (1 - F(eOut(p(t, t0, 0.45)))) * 18 - F(eIn(p(t, next - 0.25, 0.25))) * 18
            draw(ctx, fitLine(text, size: 68, maxW: 760), 96, 250 + dy, alpha: a, reveal: eOut(p(t, t0, 0.5)))
        }
    }
}

/// 9.3–14: the microphone listens, the sentence arrives word by word, and the important parts get marked.
let quoteWords = ["“the", "spare", "charger", "is", "in", "the", "blue", "tin", "on", "the", "garage", "back", "wall”"]
func quoteCard(_ ctx: CGContext, _ t: Double) {
    if t < 9.3 || t > 14.2 { return }
    let enter = eOut(p(t, 9.35, 0.45)), exit = eIn(p(t, 13.75, 0.38))
    let a = F(enter) * (1 - F(exit))
    let card = CGRect(x: 70, y: 380, width: 940, height: 600)
    ctx.saveGState()
    ctx.translateBy(x: W / 2, y: card.midY + (1 - F(enter)) * 60 - F(exit) * 90)
    ctx.scaleBy(x: 1 - F(exit) * 0.1, y: 1 - F(exit) * 0.1)
    ctx.translateBy(x: -W / 2, y: -card.midY)
    ctx.setAlpha(a)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: col(INK, 0.16))
    ctx.setFillColor(col(SHEET)); ctx.addPath(rounded(card, 44)); ctx.fillPath()
    ctx.restoreGState()
    // Microphone, with rings while it listens.
    let mic = CGPoint(x: W / 2, y: 505)
    let listening = win(t, 9.6, 12.9, 0.2, 0.4)
    for k in 0..<2 {
        let ph = (t * 0.9 + Double(k) * 0.5).truncatingRemainder(dividingBy: 1)
        let r = 60 + F(ph) * 70
        ctx.setStrokeColor(col(PURPLE, 0.35 * F(1 - ph) * listening)); ctx.setLineWidth(5)
        ctx.strokeEllipse(in: CGRect(x: mic.x - r, y: mic.y - r, width: 2 * r, height: 2 * r))
    }
    let pulse = 1 + 0.05 * F(sin(t * 7)) * listening
    ctx.setFillColor(col(PURPLE))
    ctx.fillEllipse(in: CGRect(x: mic.x - 60 * pulse, y: mic.y - 60 * pulse, width: 120 * pulse, height: 120 * pulse))
    ctx.setFillColor(col(SHEET)); ctx.setStrokeColor(col(SHEET)); ctx.setLineWidth(5); ctx.setLineCap(.round)
    ctx.addPath(rounded(CGRect(x: mic.x - 13, y: mic.y - 34, width: 26, height: 44), 13)); ctx.fillPath()
    ctx.addArc(center: CGPoint(x: mic.x, y: mic.y - 4), radius: 23, startAngle: 0.15, endAngle: .pi - 0.15, clockwise: false); ctx.strokePath()
    ctx.move(to: CGPoint(x: mic.x, y: mic.y + 19)); ctx.addLine(to: CGPoint(x: mic.x, y: mic.y + 30)); ctx.strokePath()
    // Words, laid out in two centred lines.
    let font = fraunces(58, 420, italic: true)
    let space = width(line(" ", font, col(INK)))
    let lines = [Array(0...5), Array(6...12)]
    var boxes: [Int: CGRect] = [:]
    for (li, idx) in lines.enumerated() {
        let ws = idx.map { width(line(quoteWords[$0], font, col(INK))) }
        let total = ws.reduce(0, +) + space * F(idx.count - 1)
        var x = W / 2 - total / 2
        let y: F = li == 0 ? 700 : 830
        for (j, wi) in idx.enumerated() { boxes[wi] = CGRect(x: x, y: y - 46, width: ws[j], height: 62); x += ws[j] + space }
    }
    let phrases: [([Int], Double, String)] = [([1, 2], 13.0, "Thing"), ([6, 7], 13.2, "Place"), ([10, 11, 12], 13.4, "Inside")]
    for (ws, t0, _) in phrases {
        let r = ws.map { boxes[$0]! }.reduce(boxes[ws[0]]!) { $0.union($1) }.insetBy(dx: -10, dy: -2)
        highlight(ctx, CGRect(x: r.minX, y: r.minY + 8, width: r.width, height: r.height - 4), p(t, t0, 0.28))
    }
    for (i, w) in quoteWords.enumerated() {
        let wt = 9.75 + Double(i) * 0.24
        let b = boxes[i]!
        draw(ctx, line(w, font, col(INK)), b.minX, b.maxY - 16 + (1 - F(eOut(p(t, wt, 0.25)))) * 14, alpha: F(eOut(p(t, wt, 0.2))))
    }
    for (ws, t0, label) in phrases {
        let r = ws.map { boxes[$0]! }.reduce(boxes[ws[0]]!) { $0.union($1) }
        let s = slam(t, t0 + 0.12)
        stamp(ctx, label, CGPoint(x: r.midX, y: r.maxY + 34), size: 20, color: PURPLE, rot: -3, scale: s.scale, alpha: s.alpha)
    }
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

/// Marks drawn on the phone's screen, in the recording's own pixels, so they move with it.
func phoneMarks(_ ctx: CGContext, _ t: Double) {
    drawLoop(ctx, CGPoint(x: 520, y: 1640), rx: 480, ry: 96, rot: -1.5, lineWidth: 15, progress: eIO(p(t, 16.3, 0.6)), alpha: win(t, 16.3, 18.5, 0.05, 0.3), seed: 0.7)
    drawLoop(ctx, CGPoint(x: 965, y: 590), rx: 215, ry: 64, rot: -3, lineWidth: 13, progress: eIO(p(t, 24.7, 0.55)), alpha: win(t, 24.7, 26.55, 0.05, 0.25), seed: 1.9)
    drawLoop(ctx, CGPoint(x: 440, y: 1552), rx: 205, ry: 78, rot: -3, lineWidth: 13, progress: eIO(p(t, 33.25, 0.5)), alpha: win(t, 33.25, 34.6, 0.05, 0.3), seed: 3.1)
    drawLoop(ctx, CGPoint(x: 410, y: 2075), rx: 330, ry: 62, rot: -2, lineWidth: 12, progress: eIO(p(t, 42.55, 0.5)), alpha: win(t, 42.55, 43.75, 0.05, 0.3), seed: 4.4)
}

/// Stamps and lines that sit over the phone.
func overPhone(_ ctx: CGContext, _ t: Double) {
    // Find: the answer, stamped.
    let hs = slam(t, 25.35)
    stamp(ctx, "Hall closet", CGPoint(x: 640, y: 870), size: 46, color: PURPLE, rot: -4, scale: hs.scale, alpha: hs.alpha * win(t, 25.3, 26.55, 0.01, 0.3), fill: col(PAPER, 0.92))
    plate(ctx, "Or ask Siri: “Where's my passport in Hereabouts?”", y: 1205, alpha: win(t, 25.75, 26.6, 0.35, 0.3), size: 32)
    // Lend: the two stamps land big, then settle into their places on the screen.
    if t > 29.8 && t < 32.3, let pose = phonePose(t) {
        let settle = eIO(p(t, 31.3, 0.62))
        let a1 = slam(t, 29.9), a2 = slam(t, 30.45)
        let fade = 1 - F(eOut(p(t, 31.88, 0.22)))
        let d1 = onPhone(pose, 252, 500), d2 = onPhone(pose, 752, 490)
        let sc1 = mix(1, 16.5 / 64, settle), sc2 = mix(1, 16.5 / 40, settle)
        stamp(ctx, "With Sam", CGPoint(x: mix(540, d1.x, settle), y: mix(560, d1.y, settle)), size: 64, color: PURPLE, rot: -3, scale: a1.scale * sc1, alpha: a1.alpha * fade, fill: col(PAPER, 0.95 * (1 - F(settle))))
        stamp(ctx, "Ask for it back: in 5 days", CGPoint(x: mix(540, d2.x, settle), y: mix(720, d2.y, settle)), size: 40, color: INK, rot: -3, scale: a2.scale * sc2, alpha: a2.alpha * fade, fill: col(PAPER, 0.95 * (1 - F(settle))))
    }
    plate(ctx, "A reminder on the day. One tap to text them.", y: 1205, alpha: win(t, 33.55, 34.65, 0.35, 0.25), size: 36)
}

/// 35–40: notebook cards that open into each other, Garage › Back wall › Rack 2.
struct Card { let title: String; let label: String; let rows: [(String, String)] }
let cards = [
    Card(title: "Garage", label: "Places inside", rows: [("Back wall", "3 things"), ("Workbench", "5 things"), ("Shelf by the door", "2 things")]),
    Card(title: "Back wall", label: "Places inside", rows: [("Rack 2", "2 things"), ("Blue tin", "1 thing"), ("Hooks", "3 things")]),
    Card(title: "Rack 2", label: "Things here", rows: [("Cordless drill", "@With Sam"), ("Ski goggles", "Packed for Ski trip")]),
]
let CARD = CGRect(x: 90, y: 450, width: 900, height: 640)
func rowRect(_ i: Int) -> CGRect { CGRect(x: CARD.minX + 28, y: CARD.minY + 196 + F(i) * 118, width: CARD.width - 56, height: 100) }
func drawCard(_ ctx: CGContext, _ c: Card, hilite: Double, t: Double) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 46, color: col(INK, 0.15))
    ctx.setFillColor(col(SHEET)); ctx.addPath(rounded(CARD, 44)); ctx.fillPath()
    ctx.restoreGState()
    draw(ctx, line(c.title, fraunces(70, 520), col(INK)), CARD.minX + 56, CARD.minY + 110)
    draw(ctx, line(c.label.uppercased(), atk(22, bold: true), col(PENCIL), kern: 2.5), CARD.minX + 58, CARD.minY + 166)
    for (i, (name, detail)) in c.rows.enumerated() {
        let r = rowRect(i)
        if i == 0 && hilite > 0 { ctx.setFillColor(col(HILITE, F(hilite))); ctx.addPath(rounded(r, 26)); ctx.fillPath() }
        let nl = line(name, fraunces(46, 500), col(INK))
        let base = r.midY + 15
        draw(ctx, nl, r.minX + 28, base)
        var detailLeft: F
        if detail.hasPrefix("@") {
            let sz = stampSize(String(detail.dropFirst()), 22)
            stamp(ctx, String(detail.dropFirst()), CGPoint(x: r.maxX - 28 - sz.width / 2, y: r.midY), size: 22, color: PURPLE)
            detailLeft = r.maxX - 28 - sz.width
        } else {
            let dl = line(detail, atk(30), col(PENCIL))
            draw(ctx, dl, r.maxX - 28, base, align: .right)
            detailLeft = r.maxX - 28 - width(dl)
        }
        ctx.setFillColor(col(LEADER))
        var x = r.minX + 28 + width(nl) + 18
        while x < detailLeft - 18 { ctx.fillEllipse(in: CGRect(x: x, y: base - 6, width: 5, height: 5)); x += 13 }
    }
    _ = t
}
func places(_ ctx: CGContext, _ t: Double) {
    if t < 35.2 || t > 40.2 { return }
    let z1 = eIO(p(t, 36.7, 0.75)), z2 = eIO(p(t, 38.0, 0.75))
    let exit = eIn(p(t, 39.75, 0.4))
    let enter = eOut(p(t, 35.3, 0.5))
    ctx.saveGState()
    ctx.translateBy(x: 0, y: (1 - F(enter)) * 80 - F(exit) * 120)
    ctx.setAlpha(F(enter) * (1 - F(exit)))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    let levels = [0.0, z1, z2]
    for k in 0..<3 {
        let opened = levels[k]                   // how far this card has opened out of the last one
        let leaving = k < 2 ? levels[k + 1] : 0  // how far it has zoomed past into the next
        if k > 0 && opened <= 0 { continue }
        if leaving >= 1 { continue }
        let from = rowRect(0)
        var a: F = 1
        ctx.saveGState()
        if k > 0 {
            let s = mix(0.16, 1, opened)
            let c = CGPoint(x: mix(from.midX, CARD.midX, opened), y: mix(from.midY, CARD.midY, opened))
            ctx.translateBy(x: c.x, y: c.y); ctx.scaleBy(x: s, y: s); ctx.translateBy(x: -CARD.midX, y: -CARD.midY)
            a *= F(min(1, opened * 2.5))
        }
        if leaving > 0 {
            let s = 1 + F(eIn(leaving)) * 3.2
            ctx.translateBy(x: from.midX, y: from.midY); ctx.scaleBy(x: s, y: s); ctx.translateBy(x: -from.midX, y: -from.midY)
            a *= 1 - F(min(1, leaving * 2.2))
        }
        let hl = k == 0 ? p(t, 36.25, 0.3) : (k == 1 ? p(t, 37.55, 0.3) : 0)
        layer(ctx, a) { drawCard(ctx, cards[k], hilite: hl, t: t) }
        ctx.restoreGState()
    }
    if z2 >= 1 { drawLoop(ctx, CGPoint(x: rowRect(0).midX - 20, y: rowRect(0).midY), rx: 440, ry: 74, rot: -1.5, lineWidth: 12, progress: eIO(p(t, 38.9, 0.55)), seed: 5.2) }
    // The path builds at the top.
    let crumbs = ["Garage", "Garage › Back wall", "Garage › Back wall › Rack 2"]
    let ci = z2 > 0.5 ? 2 : (z1 > 0.5 ? 1 : 0)
    draw(ctx, line(crumbs[ci], atk(36, bold: true), col(PURPLE)), 96, 380, alpha: F(eOut(p(t, 35.5, 0.4))))
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

/// 44–49: privacy, stamped.
func privacy(_ ctx: CGContext, _ t: Double) {
    if t < 44.3 || t > 49.1 { return }
    let out = 1 - F(eIn(p(t, 48.6, 0.4)))
    let st: [(String, Double, F, F, UInt32)] = [("No account", 44.45, 470, -4, PURPLE), ("No ads", 44.95, 640, 3, INK), ("No tracking", 45.45, 810, -2, PURPLE)]
    for (s, t0, y, r, c) in st {
        let a = slam(t, t0)
        stamp(ctx, s, CGPoint(x: W / 2, y: y), size: 64, color: c, rot: r, scale: a.scale, alpha: a.alpha * out)
    }
    draw(ctx, fitLine("Your notebook stays on your iPhone.", size: 58, maxW: 940), W / 2, 1030, align: .center, alpha: F(eOut(p(t, 46.2, 0.3))) * out, reveal: eOut(p(t, 46.2, 0.6)))
}

/// The app icon, with the rounded corners iOS gives it.
let iconImage: CGImage = {
    let src = loadImage(ROOT + "/Localiser/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
    let n = 1024
    let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: n, height: n), cornerWidth: 229, cornerHeight: 229, transform: nil)); ctx.clip()
    ctx.interpolationQuality = .high
    ctx.draw(src, in: CGRect(x: 0, y: 0, width: n, height: n))
    return ctx.makeImage()!
}()
let badgeImage = rasterize(NSImage(contentsOf: URL(fileURLWithPath: ROOT + "/Site/app-store-badge.svg"))!, 1077, 360)
/// 49–55: the end card.
func endCard(_ ctx: CGContext, _ t: Double) {
    if t < 49.0 { return }
    let ip = p(t, 49.1, 0.55)
    let s = F(0.6 + 0.4 * eBack(ip))
    ctx.saveGState()
    ctx.setAlpha(F(eOut(p(t, 49.1, 0.2))))
    ctx.translateBy(x: W / 2, y: 430); ctx.scaleBy(x: s, y: s)
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: col(INK, 0.22))
    drawImage(ctx, iconImage, CGRect(x: -160, y: -160, width: 320, height: 320))
    ctx.restoreGState()
    let rise = { (t0: Double) -> F in (1 - F(eOut(p(t, t0, 0.5)))) * 24 }
    draw(ctx, line("Hereabouts", fraunces(112, 520), col(INK)), W / 2, 720 + rise(49.5), align: .center, alpha: F(eOut(p(t, 49.5, 0.4))))
    draw(ctx, line("Find your things.", fraunces(56, 420, italic: true), col(PURPLE)), W / 2, 800 + rise(49.8), align: .center, alpha: F(eOut(p(t, 49.8, 0.4))))
    drawImage(ctx, badgeImage, CGRect(x: W / 2 - 180, y: 880 + rise(50.2), width: 360, height: 120), alpha: F(eOut(p(t, 50.2, 0.4))))
    draw(ctx, line("Free for your first 15 things. On iPhone and iPad.", atk(32), col(PENCIL)), W / 2, 1080 + rise(50.5), align: .center, alpha: F(eOut(p(t, 50.5, 0.4))))
    draw(ctx, line("hereaboutsapp.com", atk(34, bold: true), col(PURPLE)), W / 2, 1240 + rise(50.75), align: .center, alpha: F(eOut(p(t, 50.75, 0.4))))
}

/// A little jolt after the big stamps land.
let jolts: [(Double, F)] = [(5.88, 9), (25.48, 4), (30.03, 6), (30.58, 5), (44.58, 6), (45.08, 6), (45.58, 6)]
func shake(_ t: Double) -> CGPoint {
    var x: F = 0, y: F = 0
    for (t0, a) in jolts where t > t0 && t < t0 + 0.35 {
        let d = t - t0
        let e = F(exp(-d * 16))
        x += a * e * F(sin(d * 95)); y += a * e * F(cos(d * 71))
    }
    return CGPoint(x: x, y: y)
}

let paper = makePaper()
/// The top of the page, drawn again over whatever slides beneath it, fading out at its lower edge.
func band(_ ctx: CGContext) {
    let solid: F = 318, fade: F = 48, steps = 16
    ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: 0, width: W, height: solid)); drawImage(ctx, paper, CGRect(x: 0, y: 0, width: W, height: H)); ctx.restoreGState()
    for i in 0..<steps {
        let y0 = solid + fade * F(i) / F(steps)
        ctx.saveGState(); ctx.clip(to: CGRect(x: 0, y: y0, width: W, height: fade / F(steps) + 0.5))
        drawImage(ctx, paper, CGRect(x: 0, y: 0, width: W, height: H), alpha: 1 - F(i + 1) / F(steps + 1))
        ctx.restoreGState()
    }
}
func renderFrame(_ ctx: CGContext, _ t: Double) {
    ctx.textMatrix = .identity
    drawImage(ctx, paper, CGRect(x: 0, y: 0, width: W, height: H))
    ctx.saveGState()
    let j = shake(t)
    ctx.translateBy(x: j.x, y: j.y)
    hook(ctx, t)
    reveal(ctx, t)
    quoteCard(ctx, t)
    if let pose = phonePose(t) { drawPhone(ctx, t, pose) { phoneMarks($0, t) } }
    overPhone(ctx, t)
    places(ctx, t)
    privacy(ctx, t)
    endCard(ctx, t)
    if phonePose(t) != nil || (t > 35.2 && t < 40.2) { band(ctx) }
    header(ctx, t)
    if t >= 9.0 && t < 49.0 { drawHere(ctx, WATERMARK, scale: WATERMARK_SCALE, loop: 1, alpha: 1 - F(eIn(p(t, 48.6, 0.35)))) }
    ctx.restoreGState()
}

// MARK: output

func newContext(_ data: UnsafeMutableRawPointer?, _ bpr: Int) -> CGContext {
    let ctx = CGContext(data: data, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: bpr, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)!
    ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
    ctx.setShouldAntialias(true); ctx.interpolationQuality = .high
    return ctx
}

func stills(_ times: [Double], _ out: String) {
    let k: F = 0.36, tw = Int(W * k), th = Int(H * k), cols = min(5, times.count), rows = (times.count + cols - 1) / cols
    let sheet = CGContext(data: nil, width: tw * cols, height: (th + 24) * rows, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    sheet.setFillColor(.white); sheet.fill(CGRect(x: 0, y: 0, width: tw * cols, height: (th + 24) * rows))
    NSGraphicsContext.current = NSGraphicsContext(cgContext: sheet, flipped: false)
    for (i, t) in times.enumerated() {
        let ctx = newContext(nil, 0)
        renderFrame(ctx, t)
        let img = ctx.makeImage()!
        let X = (i % cols) * tw, Y = (rows - 1 - i / cols) * (th + 24)
        sheet.draw(img, in: CGRect(x: X, y: Y + 24, width: tw, height: th))
        (String(format: "%.2f", t) as NSString).draw(at: NSPoint(x: X + 4, y: Y + 4), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.red])
    }
    try! NSBitmapImageRep(cgImage: sheet.makeImage()!).representation(using: .jpeg, properties: [.compressionFactor: 0.85])!.write(to: URL(fileURLWithPath: out))
}

func video(_ out: String) {
    let url = URL(fileURLWithPath: out)
    try? FileManager.default.removeItem(at: url)
    let w = try! AVAssetWriter(outputURL: url, fileType: .mp4)
    let vi = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(W), AVVideoHeightKey: Int(H),
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 14_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel, AVVideoExpectedSourceFrameRateKey: 30, AVVideoMaxKeyFrameIntervalKey: 60]])
    vi.expectsMediaDataInRealTime = false
    let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vi, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(W), kCVPixelBufferHeightKey as String: Int(H)])
    w.add(vi); w.startWriting(); w.startSession(atSourceTime: .zero)
    let n = Int(DURATION * Double(FPS))
    for i in 0..<n {
        autoreleasepool {
            while !vi.isReadyForMoreMediaData { if w.status != .writing { print("writer", w.error as Any); exit(1) }; usleep(2000) }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, ad.pixelBufferPool!, &pb)
            CVPixelBufferLockBaseAddress(pb!, [])
            let ctx = newContext(CVPixelBufferGetBaseAddress(pb!), CVPixelBufferGetBytesPerRow(pb!))
            renderFrame(ctx, Double(i) / Double(FPS))
            CVPixelBufferUnlockBaseAddress(pb!, [])
            ad.append(pb!, withPresentationTime: CMTime(value: Int64(i), timescale: FPS))
            if i % 150 == 0 { FileHandle.standardError.write("frame \(i)/\(n)\n".data(using: .utf8)!) }
        }
    }
    vi.markAsFinished()
    let done = DispatchSemaphore(value: 0); w.finishWriting { done.signal() }; done.wait()
    print("video", w.status.rawValue, w.error as Any)
}

// MARK: sound

let SR = 44100.0
var LB = [Float](repeating: 0, count: Int(DURATION * SR) + 1), RB = LB     // music
var LS = LB, RS = LB                                                         // effects
func midi(_ m: Double) -> Double { 440 * pow(2, (m - 69) / 12) }
func add(_ l: inout [Float], _ r: inout [Float], _ i: Int, _ v: Double, _ pan: Double) {
    if i < 0 || i >= l.count { return }
    l[i] += Float(v * (1 - pan) * 0.5 * 2 / 1.41); r[i] += Float(v * (1 + pan) * 0.5 * 2 / 1.41)
}
/// A soft marimba: a sine with a short, bright fourth partial and a click of a tenth.
func marimba(_ t: Double, _ m: Double, _ amp: Double, pan: Double = 0, decay: Double = 2.2) {
    let f = midi(m), start = Int(t * SR), n = Int(2.6 * SR)
    for k in 0..<n {
        let x = Double(k) / SR
        let att = min(1, x / 0.004)
        let v = sin(2 * .pi * f * x) * exp(-x * decay) + 0.16 * sin(2 * .pi * f * 4 * x) * exp(-x * 11) + 0.04 * sin(2 * .pi * f * 9.9 * x) * exp(-x * 30)
        add(&LB, &RB, start + k, amp * att * v, pan)
    }
}
func bass(_ t: Double, _ m: Double, _ amp: Double) {
    let f = midi(m), start = Int(t * SR), n = Int(3.0 * SR)
    for k in 0..<n {
        let x = Double(k) / SR
        let v = (sin(2 * .pi * f * x) + 0.25 * sin(4 * .pi * f * x)) * exp(-x * 1.1) * min(1, x / 0.012)
        add(&LB, &RB, start + k, amp * v, 0)
    }
}
struct Biquad { var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0, x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
    mutating func bandpass(_ f: Double, _ q: Double) { let w = 2 * .pi * f / SR, al = sin(w) / (2 * q), a0 = 1 + al; b0 = al / a0; b1 = 0; b2 = -al / a0; a1 = -2 * cos(w) / a0; a2 = (1 - al) / a0 }
    mutating func lowpass(_ f: Double) { let w = 2 * .pi * f / SR, al = sin(w) / (2 * 0.707), a0 = 1 + al; b0 = (1 - cos(w)) / 2 / a0; b1 = (1 - cos(w)) / a0; b2 = b0; a1 = -2 * cos(w) / a0; a2 = (1 - al) / a0 }
    mutating func run(_ x: Double) -> Double { let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2; x2 = x1; x1 = x; y2 = y1; y1 = y; return y }
}
var noise = RNG(s: 99)
func white() -> Double { noise.next() * 2 - 1 }
/// A stamp: a low thump and a papery slap.
func thunk(_ t: Double, _ amp: Double) {
    let start = Int(t * SR)
    var lp = Biquad(); lp.lowpass(1800)
    for k in 0..<Int(0.45 * SR) {
        let x = Double(k) / SR
        let f = 55 + 110 * exp(-x * 22)
        let body = sin(2 * .pi * f * x) * exp(-x * 13)
        let slap = lp.run(white()) * exp(-x * 55) * 1.6
        add(&LS, &RS, start + k, amp * (body + slap), 0)
    }
}
/// A pencil writing: band-passed noise in quick strokes.
func scratch(_ t: Double, _ d: Double, _ amp: Double, centre: Double = 3200) {
    let start = Int(t * SR)
    var bp = Biquad(); bp.bandpass(centre, 0.9)
    for k in 0..<Int(d * SR) {
        let x = Double(k) / SR
        let strokes = pow(0.5 + 0.5 * sin(2 * .pi * 8.5 * x + 1), 2)
        let env = sin(.pi * x / d)
        add(&LS, &RS, start + k, amp * bp.run(white()) * strokes * env * 3, 0.15)
    }
}
func whoosh(_ t: Double, _ d: Double, _ amp: Double) {
    let start = Int(t * SR)
    var bp = Biquad()
    for k in 0..<Int(d * SR) {
        let x = Double(k) / SR
        if k % 64 == 0 { bp.bandpass(350 + 1500 * x / d, 0.8) }
        let env = pow(sin(.pi * x / d), 2)
        add(&LS, &RS, start + k, amp * bp.run(white()) * env * 3, 0)
    }
}
func tick(_ t: Double, _ amp: Double) {
    let start = Int(t * SR)
    var bp = Biquad(); bp.bandpass(4200, 1.5)
    for k in 0..<Int(0.03 * SR) { let x = Double(k) / SR; add(&LS, &RS, start + k, amp * bp.run(white()) * exp(-x * 180) * 4, 0.3) }
}

func audio(_ out: String) {
    // Music: 75 beats a minute (an eighth note every 0.4 s), D major. The questions climb, then HERE. lands on the downbeat.
    for (t, m) in [(0.12, 69.0), (0.92, 71.0), (1.72, 73.0), (2.52, 76.0)] { marimba(t, m, 0.28, pan: -0.1) }
    for m in [55.0, 59.0, 62.0] { marimba(3.85, m, 0.12, decay: 1.2) }
    for m in [57.0, 62.0, 64.0] { marimba(4.5, m, 0.12, decay: 1.2) }
    let chords: [([Double], Double)] = [([62, 66, 69, 74], 38), ([59, 62, 66, 71], 35), ([55, 59, 62, 67], 43), ([57, 61, 64, 69], 45)]
    let pattern = [0, 1, 2, 3, 2, 1, 2, 1], vel = [1.0, 0.6, 0.75, 0.62, 0.85, 0.58, 0.7, 0.55]
    let barStart = 5.75, bar = 3.2
    for b in 0..<14 {
        let (notes, root) = chords[b % 4]
        let t0 = barStart + Double(b) * bar
        bass(t0, root, 0.26); bass(t0 + 1.6, root, 0.16)
        for (i, ix) in pattern.enumerated() { marimba(t0 + Double(i) * 0.4, notes[ix], 0.15 * vel[i], pan: i % 2 == 0 ? -0.25 : 0.25) }
        if b % 2 == 0 { marimba(t0, notes[3] + 12, 0.05, pan: 0.3, decay: 1.0) }
    }
    let end = barStart + 14 * bar
    bass(end, 38, 0.3)
    for (i, m) in [62.0, 66.0, 69.0, 74.0].enumerated() { marimba(end + Double(i) * 0.06, m, 0.13, pan: Double(i) * 0.15 - 0.2, decay: 0.9) }
    marimba(end + 0.8, 86, 0.05, pan: 0.3, decay: 0.8)
    for (t, m) in [(5.75, 62.0), (5.75, 66.0), (5.75, 69.0)] { marimba(t, m, 0.12, decay: 1.0) }
    // A short room: two echoes on the music.
    for (dly, g) in [(0.13, 0.16), (0.21, 0.11)] {
        let d = Int(dly * SR)
        for i in stride(from: LB.count - 1, through: d, by: -1) { LB[i] += Float(g) * RB[i - d]; RB[i] += Float(g) * LB[i - d] }
    }
    // Effects, timed to the picture.
    for t in [0.12, 0.92, 1.72, 2.52] { scratch(t, 0.5, 0.05) }
    scratch(3.85, 0.6, 0.04); scratch(4.5, 0.55, 0.04)
    thunk(5.75, 0.75)
    scratch(5.95, 0.62, 0.04, centre: 1600)
    for t in [9.2, 14.3, 19.15, 27.15, 32.2, 35.3, 40.15, 46.2, 49.5] { scratch(t, 0.45, 0.025) }
    for t in [9.05, 19.0, 27.0, 35.15, 40.0] { thunk(t, 0.32) }
    for t in [13.12, 13.32, 13.52] { thunk(t, 0.14) }
    thunk(25.35, 0.45); thunk(29.9, 0.6); thunk(30.45, 0.55)
    for t in [44.45, 44.95, 45.45] { thunk(t, 0.62) }
    for (t, d) in [(8.45, 0.55), (13.85, 0.7), (18.4, 0.6), (26.75, 0.5), (34.65, 0.5), (36.7, 0.7), (38.0, 0.7), (39.85, 0.7), (43.8, 0.5), (49.05, 0.5)] { whoosh(t, d, 0.05) }
    for (t, d) in [(19.8, 0.8), (23.6, 0.8), (27.5, 0.7), (28.7, 0.7)] { whoosh(t, d, 0.03) }
    for t in [16.3, 24.7, 33.25, 38.9, 42.55] { scratch(t, 0.55, 0.03, centre: 1500) }
    for k in 0..<7 { tick(19.85 + Double(k) * 0.37, 0.05) }
    // Mix, fade the ends, keep it under full scale.
    var peak: Float = 0
    let fadeOut = Int(53.6 * SR)
    for i in 0..<LB.count {
        var l = LB[i] * 0.9 + LS[i], r = RB[i] * 0.9 + RS[i]
        if i > fadeOut { let g = Float(max(0, 1 - Double(i - fadeOut) / (1.4 * SR))); l *= g; r *= g }
        l = tanhf(l * 1.1) / 1.1; r = tanhf(r * 1.1) / 1.1
        LB[i] = l; RB[i] = r; peak = max(peak, abs(l), abs(r))
    }
    let norm = 0.95 / peak
    let url = URL(fileURLWithPath: out)
    try? FileManager.default.removeItem(at: url)
    let fmt = AVAudioFormat(standardFormatWithSampleRate: SR, channels: 2)!
    let file = try! AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: SR, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192000])
    let chunk = 44100
    var i = 0
    while i < LB.count {
        let n = min(chunk, LB.count - i)
        let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(n))!
        buf.frameLength = AVAudioFrameCount(n)
        for k in 0..<n { buf.floatChannelData![0][k] = LB[i + k] * norm; buf.floatChannelData![1][k] = RB[i + k] * norm }
        try! file.write(from: buf)
        i += n
    }
    print("audio peak", peak, "norm", norm)
}

// MARK: main

let args = CommandLine.arguments
DispatchQueue.global(qos: .userInitiated).async {
    switch args[1] {
    case "stills": stills(args[2].split(separator: ",").map { Double($0)! }, args[3])
    case "video": video(args[2])
    case "audio": audio(args[2])
    default: print("?")
    }
    exit(0)
}
dispatchMain()
