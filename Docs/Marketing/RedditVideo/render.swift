// Hereabouts Reddit ad: draws every frame with Core Graphics and writes H.264, then synthesizes the soundtrack.
// Run from the repository root (or set HEREABOUTS_REPO). TOUR_RECORDING and PREVIEW_RECORDING are the simulator
// recordings of testAdTour and testPreviewTour.
//   ./render video <out.mp4>              all frames, video only
//   ./render stills <t,t,...> <out.jpg>   a contact sheet of chosen moments
//   ./render audio <out.m4a>              the soundtrack
import AVFoundation
import AppKit
import CoreText

typealias F = CGFloat
let W: F = 1080, H: F = 1350
let FPS: Int32 = 30
let ENV = ProcessInfo.processInfo.environment
let ROOT = ENV["HEREABOUTS_REPO"] ?? FileManager.default.currentDirectoryPath
let TOUR_RECORDING = ENV["TOUR_RECORDING"] ?? "ad-tour.mov"
let PREVIEW_RECORDING = ENV["PREVIEW_RECORDING"] ?? "preview-tour.mov"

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

// Scene starts. Everything below is timed from these.
let SAY = 4.1, FILE = 11.9, LEND = 16.75, PRIVATE = 24.95, END = 28.65
let DURATION = 33.5

/// The phone's moves, one list for each stretch it's on screen; it eases between keyframes.
let phoneSegments: [[(Double, Pose)]] = [
    // Find: it's already rising under the question in the first frame, then drops away.
    [(0.0, P(660, 420, 540, 1500, 0.74, 4)), (0.6, P(660, 420, 540, 760, 0.74)), (3.4, P(660, 420, 540, 760, 0.74)), (3.95, P(660, 420, 540, 2400, 0.74, -5))],
    // Say it: the form with its place filled in, pushing in on the place.
    [(6.45, P(660, 1350, 540, 2400, 0.62, 6)), (7.05, P(660, 1350, 540, 880, 0.62)), (7.15, P(660, 1350, 540, 880, 0.62)),
     (7.7, P(660, 1497, 540, 830, 0.9)), (9.25, P(660, 1497, 540, 830, 0.9)), (9.75, P(660, 1497, 540, 2500, 0.9, -5))],
    // Lend it: the Lent out row, the drill, then It's back and Text Sam.
    [(LEND - 0.05, P(660, 690, 540, 2300, 0.74, 6)), (LEND + 0.55, P(660, 690, 540, 700, 0.74)), (LEND + 1.6, P(660, 690, 540, 700, 0.74)),
     (LEND + 2.3, P(660, 640, 540, 720, 0.6)), (LEND + 4.85, P(660, 640, 540, 720, 0.6)), (LEND + 5.6, P(640, 1340, 540, 830, 0.85)),
     (LEND + 7.6, P(640, 1340, 540, 830, 0.85)), (LEND + 8.15, P(640, 1340, 540, 2500, 0.85, -6))],
]
func phonePose(_ t: Double) -> Pose? {
    for keys in phoneSegments where t >= keys[0].0 && t <= keys.last!.0 {
        for i in 0..<(keys.count - 1) where t >= keys[i].0 && t <= keys[i + 1].0 {
            let (t0, a) = keys[i], (t1, b) = keys[i + 1]
            return mixPose(a, b, eIO((t - t0) / (t1 - t0)))
        }
    }
    return nil
}

/// Two recordings: 0 is testAdTour (the spare charger), 1 is testPreviewTour (lending).
let TOUR = 0, PREVIEW = 1
/// Which recording and which moment of it the phone shows.
func footage(_ t: Double) -> (Int, Double) {
    if t < 4.5 {
        // "charger" goes in at half speed, so the word can be read as it types.
        if t < 0.75 { return (TOUR, 24.30) }
        if t < 1.25 { return (TOUR, 24.30 + (t - 0.75) * 0.9) }
        return (TOUR, 25.2)
    }
    if t < 10 { return (TOUR, 16.5) }
    if t < LEND + 1.6 { return (PREVIEW, 30.9) }
    if t < LEND + 2.8 { return (PREVIEW, min(33.8, 32.6 + (t - LEND - 1.6))) }
    return (PREVIEW, 34.6)
}

func generator(_ path: String) -> AVAssetImageGenerator {
    let g = AVAssetImageGenerator(asset: AVURLAsset(url: URL(fileURLWithPath: path)))
    g.requestedTimeToleranceBefore = CMTime(value: 1, timescale: 60); g.requestedTimeToleranceAfter = .zero
    g.appliesPreferredTrackTransform = true
    return g
}
let generators = [generator(TOUR_RECORDING), generator(PREVIEW_RECORDING)]
var frameCache: [Int: CGImage] = [:]
func srcFrame(_ src: Int, _ s: Double) -> CGImage {
    let k = Int((s * 60).rounded()) * 2 + src
    if let f = frameCache[k] { return f }
    if frameCache.count > 8 { frameCache.removeAll() }
    let f = try! generators[src].copyCGImage(at: CMTime(value: Int64((s * 60).rounded()), timescale: 60), actualTime: nil)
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
    let (src, time) = footage(t)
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
    drawImage(ctx, srcFrame(src, time), screen)
    overlay(ctx)
    ctx.restoreGState()
}
func onPhone(_ pose: Pose, _ x: F, _ y: F) -> CGPoint {
    let dx = (x - pose.fx) * pose.s, dy = (y - pose.fy) * pose.s
    let r = pose.r * .pi / 180
    return CGPoint(x: pose.x + dx * cos(r) - dy * sin(r), y: pose.y + dx * sin(r) + dy * cos(r))
}

// MARK: scenes

let WATERMARK = CGPoint(x: 968, y: 116), WATERMARK_SCALE: F = 0.15
let ANSWER = CGPoint(x: 540, y: 1075), ANSWER_SCALE: F = 0.4

/// 0–4: the question, answered in the phone straight away; then the name.
func hook(_ ctx: CGContext, _ t: Double) {
    if t > 4.1 { return }
    // The question is there in the very first frame.
    let qOut = F(eIn(p(t, 2.8, 0.22)))
    let settle = 1 + 0.035 * F(1 - eOut(p(t, 0, 0.5)))
    draw(ctx, line("Where's the", fraunces(112, 520), col(INK)), W / 2, 205, align: .center, alpha: 1 - qOut, scale: settle)
    draw(ctx, line("spare charger?", fraunces(112, 520, italic: true), col(PURPLE)), W / 2, 330, align: .center, alpha: 1 - qOut, scale: settle)
    // Then the name, where the question was.
    let nOut = 1 - F(eIn(p(t, 3.8, 0.25)))
    draw(ctx, line("Hereabouts", fraunces(112, 520), col(INK)), W / 2, 205, align: .center, alpha: F(eOut(p(t, 3.05, 0.3))) * nOut, reveal: eOut(p(t, 3.05, 0.45)))
    draw(ctx, line("remembered.", fraunces(112, 520, italic: true), col(PURPLE)), W / 2, 330, align: .center, alpha: F(eOut(p(t, 3.25, 0.3))) * nOut, reveal: eOut(p(t, 3.25, 0.45)))
}
/// The answer, over the phone: HERE. lands below the result, the path is spelled out, then the stamp flies to the corner.
func answer(_ ctx: CGContext, _ t: Double) {
    if t < 1.9 || t > 3.9 { return }
    let s = slam(t, 1.95)
    let fly = eIO(p(t, 3.35, 0.5))
    let c = CGPoint(x: mix(ANSWER.x, WATERMARK.x, fly), y: mix(ANSWER.y, WATERMARK.y, fly))
    drawHere(ctx, c, scale: mix(ANSWER_SCALE, WATERMARK_SCALE, fly), loop: eIO(p(t, 2.05, 0.5)), stampScale: s.scale, stampAlpha: s.alpha)
    pill(ctx, "Garage › Back wall › Blue tin", y: 1250, alpha: win(t, 2.25, 3.25, 0.3, 0.25), font: fraunces(54, 500))
}

struct Header { let stamp: String; let t0: Double; let t1: Double; let lines: [(String, Double)] }
let headers = [
    Header(stamp: "Say it", t0: SAY, t1: FILE - 0.15, lines: [("Save it when you put it away.", SAY + 0.1), ("Hands full? Tell Siri.", 9.6)]),
    Header(stamp: "File it", t0: FILE, t1: LEND - 0.15, lines: [("Save the exact shelf or box.", FILE + 0.1)]),
    Header(stamp: "Lend it", t0: LEND, t1: PRIVATE - 0.15, lines: [("Keep track of who borrowed it.", LEND + 0.15), ("When it's due, tap to text Sam.", LEND + 5.0)]),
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
            draw(ctx, fitLine(text, size: 68, maxW: 800), 96, 250 + dy, alpha: a, reveal: eOut(p(t, t0, 0.5)))
        }
    }
}

/// A white pill with a soft shadow, for one line over the picture.
func pill(_ ctx: CGContext, _ text: String, y: F, alpha: F, font: CTFont, color: UInt32 = INK) {
    if alpha <= 0.001 { return }
    let l = line(text, font, col(color))
    let size = CTFontGetSize(font)
    let w = width(l) + size * 1.6
    let lift = (1 - alpha) * 24
    ctx.saveGState()
    ctx.setAlpha(alpha)
    let r = CGRect(x: W / 2 - w / 2, y: y - size * 1.05 + lift, width: w, height: size * 1.95)
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: col(INK, 0.22))
    ctx.setFillColor(col(SHEET)); ctx.addPath(rounded(r, r.height / 2)); ctx.fillPath()
    ctx.restoreGState()
    draw(ctx, l, W / 2, y + size * 0.3 + lift, align: .center, alpha: alpha)
}

func micButton(_ ctx: CGContext, _ c: CGPoint, _ t: Double, listening: F) {
    for k in 0..<2 {
        let ph = (t * 0.9 + Double(k) * 0.5).truncatingRemainder(dividingBy: 1)
        let r = 60 + F(ph) * 70
        ctx.setStrokeColor(col(PURPLE, 0.35 * F(1 - ph) * listening)); ctx.setLineWidth(5)
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }
    let pulse = 1 + 0.05 * F(sin(t * 7)) * listening
    ctx.setFillColor(col(PURPLE))
    ctx.fillEllipse(in: CGRect(x: c.x - 60 * pulse, y: c.y - 60 * pulse, width: 120 * pulse, height: 120 * pulse))
    ctx.setFillColor(col(SHEET)); ctx.setStrokeColor(col(SHEET)); ctx.setLineWidth(5); ctx.setLineCap(.round)
    ctx.addPath(rounded(CGRect(x: c.x - 13, y: c.y - 34, width: 26, height: 44), 13)); ctx.fillPath()
    ctx.addArc(center: CGPoint(x: c.x, y: c.y - 4), radius: 23, startAngle: 0.15, endAngle: .pi - 0.15, clockwise: false); ctx.strokePath()
    ctx.move(to: CGPoint(x: c.x, y: c.y + 19)); ctx.addLine(to: CGPoint(x: c.x, y: c.y + 30)); ctx.strokePath()
}
/// A white card that rises, holds and leaves; `body` draws inside it.
func card(_ ctx: CGContext, _ t: Double, _ t0: Double, _ t1: Double, _ r: CGRect, _ body: () -> Void) {
    if t < t0 || t > t1 + 0.4 { return }
    let enter = eOut(p(t, t0, 0.4)), exit = eIn(p(t, t1, 0.35))
    ctx.saveGState()
    ctx.translateBy(x: W / 2, y: r.midY + (1 - F(enter)) * 60 - F(exit) * 90)
    ctx.scaleBy(x: 1 - F(exit) * 0.1, y: 1 - F(exit) * 0.1)
    ctx.translateBy(x: -W / 2, y: -r.midY)
    layer(ctx, F(enter) * (1 - F(exit))) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: col(INK, 0.16))
        ctx.setFillColor(col(SHEET)); ctx.addPath(rounded(r, 44)); ctx.fillPath()
        ctx.restoreGState()
        body()
    }
    ctx.restoreGState()
}

/// Say it: the sentence arrives word by word and its three parts are marked.
let quoteWords = ["“the", "spare", "charger", "is", "in", "the", "blue", "tin", "on", "the", "garage", "back", "wall”"]
func quoteCard(_ ctx: CGContext, _ t: Double) {
    card(ctx, t, SAY + 0.25, 6.35, CGRect(x: 70, y: 400, width: 940, height: 560)) {
        micButton(ctx, CGPoint(x: W / 2, y: 520), t, listening: win(t, SAY + 0.4, 5.9, 0.2, 0.3))
        let font = fraunces(58, 420, italic: true)
        let space = width(line(" ", font, col(INK)))
        var boxes: [Int: CGRect] = [:]
        for (li, idx) in [Array(0...5), Array(6...12)].enumerated() {
            let ws = idx.map { width(line(quoteWords[$0], font, col(INK))) }
            var x = W / 2 - (ws.reduce(0, +) + space * F(idx.count - 1)) / 2
            let y: F = li == 0 ? 720 : 840
            for (j, wi) in idx.enumerated() { boxes[wi] = CGRect(x: x, y: y - 46, width: ws[j], height: 62); x += ws[j] + space }
        }
        for (ws, t0) in [([1, 2], 5.95), ([6, 7], 6.1), ([10, 11, 12], 6.25)] {
            let r = ws.map { boxes[$0]! }.reduce(boxes[ws[0]]!) { $0.union($1) }.insetBy(dx: -10, dy: -2)
            highlight(ctx, CGRect(x: r.minX, y: r.minY + 8, width: r.width, height: r.height - 4), p(t, t0, 0.25))
        }
        for (i, w) in quoteWords.enumerated() {
            let wt = SAY + 0.45 + Double(i) * 0.11
            let b = boxes[i]!
            draw(ctx, line(w, font, col(INK)), b.minX, b.maxY - 16 + (1 - F(eOut(p(t, wt, 0.22)))) * 14, alpha: F(eOut(p(t, wt, 0.18))))
        }
    }
}
/// Say it, hands free: the Siri phrase the app answers to.
func siriCard(_ ctx: CGContext, _ t: Double) {
    card(ctx, t, 9.65, 11.45, CGRect(x: 70, y: 420, width: 940, height: 560)) {
        micButton(ctx, CGPoint(x: W / 2, y: 545), t, listening: win(t, 9.75, 11.2, 0.2, 0.3))
        let f = fraunces(60, 420, italic: true)
        draw(ctx, line("“Write something down", f, col(INK)), W / 2, 740, align: .center, alpha: F(eOut(p(t, 9.85, 0.25))))
        draw(ctx, line("in Hereabouts”", f, col(INK)), W / 2, 820, align: .center, alpha: F(eOut(p(t, 10.0, 0.25))))
        draw(ctx, line("It asks what and where, then writes it down.", atk(30), col(PENCIL)), W / 2, 905, align: .center, alpha: F(eOut(p(t, 10.3, 0.3))))
    }
}

/// Marks drawn on the phone's screen, in the recording's own pixels, so they move with it.
func phoneMarks(_ ctx: CGContext, _ t: Double) {
    if t < 4 {
        drawLoop(ctx, CGPoint(x: 600, y: 628), rx: 345, ry: 44, rot: -1.5, lineWidth: 13, progress: eIO(p(t, 1.4, 0.5)), alpha: win(t, 1.4, 3.3, 0.05, 0.3), seed: 0.7)
    } else if t < 10 {
        drawLoop(ctx, CGPoint(x: 450, y: 1497), rx: 395, ry: 82, rot: -1.5, lineWidth: 12, progress: eIO(p(t, 7.75, 0.5)), alpha: win(t, 7.75, 9.3, 0.05, 0.3), seed: 1.9)
    } else {
        drawLoop(ctx, CGPoint(x: 440, y: 1552), rx: 205, ry: 78, rot: -3, lineWidth: 13, progress: eIO(p(t, LEND + 5.7, 0.5)), alpha: win(t, LEND + 5.7, LEND + 7.6, 0.05, 0.3), seed: 3.1)
    }
}

/// Stamps that land over the phone.
func overPhone(_ ctx: CGContext, _ t: Double) {
    let w = slam(t, 8.45)
    stamp(ctx, "Written down", CGPoint(x: 700, y: 1010), size: 46, color: PURPLE, rot: -5, scale: w.scale, alpha: w.alpha * win(t, 8.4, 9.05, 0.01, 0.18), fill: col(PAPER, 0.94))
    // Lend: the two stamps land big, then settle into their places on the screen.
    if t > LEND + 2.9 && t < LEND + 5.0, let pose = phonePose(t) {
        let settle = eIO(p(t, LEND + 4.15, 0.62))
        let a1 = slam(t, LEND + 3.0), a2 = slam(t, LEND + 3.5)
        let fade = 1 - F(eOut(p(t, LEND + 4.73, 0.22)))
        let d1 = onPhone(pose, 252, 500), d2 = onPhone(pose, 752, 490)
        // The app's stamps are 11 pt, 33 pixels in the recording.
        let sc1 = mix(1, 33 * pose.s / 64, settle), sc2 = mix(1, 33 * pose.s / 40, settle)
        stamp(ctx, "With Sam", CGPoint(x: mix(540, d1.x, settle), y: mix(560, d1.y, settle)), size: 64, color: PURPLE, rot: -3, scale: a1.scale * sc1, alpha: a1.alpha * fade, fill: col(PAPER, 0.95 * (1 - F(settle))))
        stamp(ctx, "Ask for it back: in 5 days", CGPoint(x: mix(540, d2.x, settle), y: mix(720, d2.y, settle)), size: 40, color: INK, rot: -3, scale: a2.scale * sc2, alpha: a2.alpha * fade, fill: col(PAPER, 0.95 * (1 - F(settle))))
    }
}

/// File it: notebook cards that open into each other, Garage › Back wall › Blue tin.
let GREEN: UInt32 = 0x2E6B3F
struct Card { let title: String; let label: String; let rows: [(String, String)] }
let cards = [
    Card(title: "Garage", label: "Places inside", rows: [("Back wall", "4 things"), ("Workbench", "5 things"), ("Shelf by the door", "2 things")]),
    Card(title: "Back wall", label: "Places inside", rows: [("Blue tin", "1 thing"), ("Rack 2", "2 things"), ("Hooks", "3 things")]),
    Card(title: "Blue tin", label: "Things here", rows: [("Spare charger", "@At home")]),
]
let CARD = CGRect(x: 90, y: 450, width: 900, height: 640)
func rowRect(_ i: Int) -> CGRect { CGRect(x: CARD.minX + 28, y: CARD.minY + 196 + F(i) * 118, width: CARD.width - 56, height: 100) }
func drawCard(_ ctx: CGContext, _ c: Card, hilite: Double) {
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
            let text = String(detail.dropFirst())
            let sz = stampSize(text, 22)
            stamp(ctx, text, CGPoint(x: r.maxX - 28 - sz.width / 2, y: r.midY), size: 22, color: GREEN)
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
}
func places(_ ctx: CGContext, _ t: Double) {
    if t < FILE || t > LEND - 0.1 { return }
    let z1 = eIO(p(t, FILE + 1.3, 0.75)), z2 = eIO(p(t, FILE + 2.65, 0.75))
    let exit = eIn(p(t, LEND - 0.5, 0.4))
    let enter = eOut(p(t, FILE + 0.1, 0.5))
    ctx.saveGState()
    ctx.translateBy(x: 0, y: (1 - F(enter)) * 80 - F(exit) * 120)
    layer(ctx, F(enter) * (1 - F(exit))) {
        let levels = [0.0, z1, z2]
        for k in 0..<3 {
            let opened = levels[k], leaving = k < 2 ? levels[k + 1] : 0
            if (k > 0 && opened <= 0) || leaving >= 1 { continue }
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
            let hl = k == 0 ? p(t, FILE + 0.95, 0.3) : (k == 1 ? p(t, FILE + 2.3, 0.3) : 0)
            layer(ctx, a) { drawCard(ctx, cards[k], hilite: hl) }
            ctx.restoreGState()
        }
        if z2 >= 1 { drawLoop(ctx, CGPoint(x: rowRect(0).midX - 20, y: rowRect(0).midY), rx: 440, ry: 74, rot: -1.5, lineWidth: 12, progress: eIO(p(t, FILE + 3.55, 0.55)), seed: 5.2) }
        let crumbs = ["Garage", "Garage › Back wall", "Garage › Back wall › Blue tin"]
        let ci = z2 > 0.5 ? 2 : (z1 > 0.5 ? 1 : 0)
        draw(ctx, line(crumbs[ci], atk(38, bold: true), col(PURPLE)), 96, 385, alpha: F(eOut(p(t, FILE + 0.3, 0.4))))
    }
    ctx.restoreGState()
}

/// Private: three stamps, then where the notebook lives.
func privacy(_ ctx: CGContext, _ t: Double) {
    if t < PRIVATE || t > END + 0.1 { return }
    let out = 1 - F(eIn(p(t, END - 0.4, 0.4)))
    let st: [(String, Double, F, F, UInt32)] = [("No account", 0.15, 470, -4, PURPLE), ("No ads", 0.6, 640, 3, INK), ("No tracking", 1.05, 810, -2, PURPLE)]
    for (s, d, y, r, c) in st {
        let a = slam(t, PRIVATE + d)
        stamp(ctx, s, CGPoint(x: W / 2, y: y), size: 64, color: c, rot: r, scale: a.scale, alpha: a.alpha * out)
    }
    draw(ctx, fitLine("Saved on your device.", size: 64, maxW: 940), W / 2, 1040, align: .center, alpha: F(eOut(p(t, PRIVATE + 1.7, 0.3))) * out, reveal: eOut(p(t, PRIVATE + 1.7, 0.5)))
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
/// The end card: everything on it within a second, then held.
func endCard(_ ctx: CGContext, _ t: Double) {
    if t < END { return }
    let s = F(0.6 + 0.4 * eBack(p(t, END + 0.05, 0.5)))
    ctx.saveGState()
    ctx.setAlpha(F(eOut(p(t, END + 0.05, 0.2))))
    ctx.translateBy(x: W / 2, y: 400); ctx.scaleBy(x: s, y: s)
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 50, color: col(INK, 0.22))
    drawImage(ctx, iconImage, CGRect(x: -150, y: -150, width: 300, height: 300))
    ctx.restoreGState()
    let rise = { (t0: Double) -> F in (1 - F(eOut(p(t, t0, 0.45)))) * 22 }
    let fade = { (t0: Double) -> F in F(eOut(p(t, t0, 0.35))) }
    draw(ctx, line("Hereabouts", fraunces(104, 520), col(INK)), W / 2, 680 + rise(END + 0.25), align: .center, alpha: fade(END + 0.25))
    draw(ctx, fitLine("Try it free for your first 15 things.", size: 54, maxW: 960, color: PURPLE, weight: 480), W / 2, 780 + rise(END + 0.45), align: .center, alpha: fade(END + 0.45))
    draw(ctx, line("Unlimited from $2.99 a month.", atk(36), col(PENCIL)), W / 2, 845 + rise(END + 0.55), align: .center, alpha: fade(END + 0.55))
    drawImage(ctx, badgeImage, CGRect(x: W / 2 - 180, y: 905 + rise(END + 0.65), width: 360, height: 120), alpha: fade(END + 0.65))
    draw(ctx, line("For iPhone and iPad", atk(32), col(PENCIL)), W / 2, 1095 + rise(END + 0.8), align: .center, alpha: fade(END + 0.8))
    draw(ctx, line("hereaboutsapp.com", atk(32, bold: true), col(PURPLE)), W / 2, 1230 + rise(END + 0.9), align: .center, alpha: fade(END + 0.9))
}

/// A little jolt after the big stamps land.
let jolts: [(Double, F)] = [(2.08, 8), (8.58, 4), (LEND + 3.13, 6), (LEND + 3.63, 5), (PRIVATE + 0.28, 6), (PRIVATE + 0.73, 6), (PRIVATE + 1.18, 6)]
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
func band(_ ctx: CGContext, solid: F = 318) {
    let fade: F = 48, steps = 16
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
    quoteCard(ctx, t)
    siriCard(ctx, t)
    let pose = phonePose(t)
    if let pose { drawPhone(ctx, t, pose) { phoneMarks($0, t) } }
    overPhone(ctx, t)
    places(ctx, t)
    privacy(ctx, t)
    endCard(ctx, t)
    if pose != nil || (t > FILE && t < LEND) { band(ctx, solid: t < 4.2 ? 400 : 318) }
    hook(ctx, t)
    answer(ctx, t)
    header(ctx, t)
    if t >= 3.85 && t < END { drawHere(ctx, WATERMARK, scale: WATERMARK_SCALE, loop: 1, alpha: 1 - F(eIn(p(t, END - 0.4, 0.35)))) }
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
    // Music: 75 beats a minute (an eighth note every 0.4 s), D major. A pickup under the question, then the groove
    // starts as HERE. lands on the answer.
    marimba(0.02, 69, 0.2, pan: -0.1); marimba(0.8, 71, 0.14, pan: 0.1); marimba(1.2, 73, 0.14, pan: -0.1)
    let chords: [([Double], Double)] = [([62, 66, 69, 74], 38), ([59, 62, 66, 71], 35), ([55, 59, 62, 67], 43), ([57, 61, 64, 69], 45)]
    let pattern = [0, 1, 2, 3, 2, 1, 2, 1], vel = [1.0, 0.6, 0.75, 0.62, 0.85, 0.58, 0.7, 0.55]
    let barStart = 1.95, bar = 3.2, bars = 9
    for b in 0..<bars {
        let (notes, root) = chords[b % 4]
        let t0 = barStart + Double(b) * bar
        bass(t0, root, 0.26); bass(t0 + 1.6, root, 0.16)
        for (i, ix) in pattern.enumerated() { marimba(t0 + Double(i) * 0.4, notes[ix], 0.15 * vel[i], pan: i % 2 == 0 ? -0.25 : 0.25) }
        if b % 2 == 0 { marimba(t0, notes[3] + 12, 0.05, pan: 0.3, decay: 1.0) }
    }
    let end = barStart + Double(bars) * bar
    bass(end, 38, 0.3)
    for (i, m) in [62.0, 66.0, 69.0, 74.0].enumerated() { marimba(end + Double(i) * 0.06, m, 0.13, pan: Double(i) * 0.15 - 0.2, decay: 0.9) }
    marimba(end + 0.8, 86, 0.05, pan: 0.3, decay: 0.8)
    for m in [62.0, 66.0, 69.0] { marimba(barStart, m, 0.12, decay: 1.0) }
    // A short room: two echoes on the music.
    for (dly, g) in [(0.13, 0.16), (0.21, 0.11)] {
        let d = Int(dly * SR)
        for i in stride(from: LB.count - 1, through: d, by: -1) { LB[i] += Float(g) * RB[i - d]; RB[i] += Float(g) * LB[i - d] }
    }
    // Effects, timed to the picture.
    for k in 0..<7 { tick(0.78 + Double(k) * 0.065, 0.05) }
    thunk(1.95, 0.75)
    scratch(1.4, 0.5, 0.03, centre: 1500); scratch(2.05, 0.5, 0.035, centre: 1600)
    for t in [3.05, SAY + 0.1, 9.6, FILE + 0.1, LEND + 0.15, LEND + 5.0, PRIVATE + 1.7] { scratch(t, 0.45, 0.025) }
    for t in [SAY, FILE, LEND] { thunk(t, 0.32) }
    for t in [5.95, 6.1, 6.25] { scratch(t, 0.25, 0.02, centre: 2400) }
    thunk(8.45, 0.45)
    thunk(LEND + 3.0, 0.6); thunk(LEND + 3.5, 0.55)
    for d in [0.15, 0.6, 1.05] { thunk(PRIVATE + d, 0.62) }
    for (t, d) in [(0.0, 0.6), (3.35, 0.6), (6.4, 0.6), (9.25, 0.5), (FILE + 1.3, 0.7), (FILE + 2.65, 0.7), (LEND - 0.5, 0.6), (LEND + 7.6, 0.5), (END, 0.5)] { whoosh(t, d, 0.05) }
    for (t, d) in [(7.15, 0.6), (LEND + 1.6, 0.7), (LEND + 4.85, 0.7)] { whoosh(t, d, 0.03) }
    for t in [7.75, FILE + 3.55, LEND + 5.7] { scratch(t, 0.55, 0.03, centre: 1500) }
    // Mix, fade the ends, keep it under full scale.
    var peak: Float = 0
    let fadeOut = Int((DURATION - 1.3) * SR)
    for i in 0..<LB.count {
        var l = LB[i] * 0.9 + LS[i], r = RB[i] * 0.9 + RS[i]
        if i > fadeOut { let g = Float(max(0, 1 - Double(i - fadeOut) / (1.25 * SR))); l *= g; r *= g }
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
