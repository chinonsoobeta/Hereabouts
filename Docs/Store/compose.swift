// Sets the store screenshots on paper with a headline above each one, in the app's own type and colours.
// Run from the repository root:
//   swiftc -O Docs/Store/compose.swift -o <somewhere>/compose
//   <somewhere>/compose iphone <folder of testStoreScreenshots shots> <out folder>
//   <somewhere>/compose ipad <folder of testIPadStoreScreenshots shots> <out folder>
// The marigold marks find their words by reading the picture (Vision), so a retake needs nothing moved by hand. A word
// that isn't there stops the run.
import AppKit
import Vision

typealias F = CGFloat
struct Failure: Error, CustomStringConvertible { let description: String; init(_ d: String) { description = d } }

// MARK: What goes on each one

/// A mark on the words `text`; `after` is something higher up the picture that it must come below. A circle can sit a
/// little to the right (`nudge`) or leave more room (`room`), both in pen widths.
enum Mark { case circle(_ text: String, after: String = "", nudge: F = 0, room: F = 0), underline(_ text: String), arrow(from: String, to: String), stamp(_ text: String, beside: String) }
struct Sheet { let file: String; let headline: [String]; let line: String; let marks: [Mark] }

let iphone = [
    Sheet(file: "1-find", headline: ["Where did", "I put that?"], line: "Find the exact shelf, drawer or box.", marks: [.circle("Blue tin", after: "Spare charger", nudge: 1.2)]),
    Sheet(file: "2-voice", headline: ["Just say", "where it is."], line: "Check it before you save.", marks: [.underline("The spare charger is in the blue tin on the back"), .underline("wall of the garage")]),
    Sheet(file: "3-move", headline: ["Moved it?", "Tell Hereabouts."], line: "Keep the same thing and its history.", marks: [.arrow(from: "Blue tin", to: "Left drawer")]),
    Sheet(file: "4-lending", headline: ["Who borrowed", "my drill?"], line: "Remember who has it and when to ask.", marks: [.circle("WITH SAM", room: 1.8)]),
    Sheet(file: "5-packing", headline: ["Pack by room.", "Unpack at home."], line: "Reuse your packing list next time.", marks: [.circle("Base layers")]),
    Sheet(file: "6-private", headline: ["Your notebook.", "Your business."], line: "No account, ads or tracking.", marks: [.underline("You don't need an account. There's no"), .underline("advertising or analytics"), .stamp("Pay once for Unlimited", beside: "Help")]),
]
let ipad = [
    Sheet(file: "1-places", headline: ["See where everything belongs."], line: "Every room, shelf and box, with what's inside.", marks: [.circle("Blue tin", after: "AT HOME", nudge: 1)]),
    Sheet(file: "2-find", headline: ["Find it across your whole notebook."], line: "Home, the cabin and everywhere else you keep things.", marks: [.underline("At Cabin")]),
    Sheet(file: "3-move", headline: ["Tell Hereabouts when things move."], line: "Say it, check it, then tap Move it.", marks: [.arrow(from: "Blue tin", to: "Left drawer")]),
    Sheet(file: "4-lending", headline: ["Know who has what."], line: "Remember when to ask for it back.", marks: [.circle("WITH SAM", room: 1.8)]),
    Sheet(file: "5-packing", headline: ["See what's left to pack."], line: "What's packed sits beside what isn't.", marks: [.circle("Base layers")]),
    Sheet(file: "6-private", headline: ["Keep your notebook private."], line: "No account. No ads. No tracking.", marks: [.underline("You don't need an account. There's no advertising or"), .underline("analytics.")]),
]
/// Sizes are App Store Connect's 6.9-inch iPhone upright and 13-inch iPad on its side.
struct Layout { let size: CGSize, headline: F, leading: F, top: F, sub: F, screenTop: F, screenWidth: F, corner: F }
let layouts = ["iphone": Layout(size: CGSize(width: 1320, height: 2868), headline: 152, leading: 158, top: 236, sub: 56, screenTop: 600, screenWidth: 1090, corner: 112),
               "ipad": Layout(size: CGSize(width: 2752, height: 2064), headline: 136, leading: 140, top: 178, sub: 58, screenTop: 356, screenWidth: 2290, corner: 44)]

// MARK: Colour and type, from the app

func col(_ hex: UInt32, _ a: F = 1) -> CGColor { CGColor(srgbRed: F((hex >> 16) & 255) / 255, green: F((hex >> 8) & 255) / 255, blue: F(hex & 255) / 255, alpha: a) }
let PAPER: UInt32 = 0xF6F1E9, LILAC: UInt32 = 0xECE5F3, INK: UInt32 = 0x241B3D, PURPLE: UInt32 = 0x5B3DB8, PENCIL: UInt32 = 0x655C7A, MARIGOLD: UInt32 = 0xF4A63A, RULE: UInt32 = 0xD9D0E6
for f in ["AtkinsonHyperlegible-Regular.ttf", "AtkinsonHyperlegible-Bold.ttf", "Fraunces[SOFT,WONK,opsz,wght].ttf"] {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/Localiser/Design/Fonts/" + f) as CFURL, .process, nil)
}
func fraunces(_ size: F) -> CTFont {
    let axes: [NSNumber: NSNumber] = [NSNumber(value: 2003265652): 560, NSNumber(value: 1869640570): 60] // weight, optical size
    return CTFontCreateCopyWithAttributes(CTFontCreateWithName("Fraunces-Regular" as CFString, size, nil), size, nil,
                                          CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute as String: axes] as CFDictionary))
}
func atkinson(_ size: F, bold: Bool = false) -> CTFont { CTFontCreateWithName((bold ? "AtkinsonHyperlegible-Bold" : "AtkinsonHyperlegible-Regular") as CFString, size, nil) }
func text(_ s: String, _ font: CTFont, _ color: CGColor, kern: F = 0) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): font, .init(kCTForegroundColorAttributeName as String): color, .init(kCTKernAttributeName as String): kern]))
}
func width(_ l: CTLine) -> F { F(CTLineGetTypographicBounds(l, nil, nil, nil)) }

// MARK: Reading the picture

struct Page {
    let observations: [(text: VNRecognizedText, box: CGRect)], size: CGSize
    init(_ image: CGImage) throws {
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.usesLanguageCorrection = false; request.recognitionLanguages = ["en-US"]
        request.minimumTextHeight = 0.004
        try VNImageRequestHandler(cgImage: image).perform([request])
        observations = (request.results ?? []).compactMap { o in o.topCandidates(1).first.map { ($0, o.boundingBox) } }.sorted { $0.1.maxY > $1.1.maxY }
        size = CGSize(width: image.width, height: image.height)
    }
    /// Where the words are, in the picture's pixels from its top left.
    func find(_ words: String, after: String = "") throws -> CGRect {
        // Apostrophes are left out on both sides: the reader drops one now and then.
        func plain(_ s: String) -> [(Character, String.Index)] { s.indices.compactMap { "'’".contains(s[$0]) ? nil : (Character(s[$0].lowercased()), $0) } }
        let wanted = plain(words).map(\.0)
        let below = after.isEmpty ? 0 : try find(after).minY - size.height * 0.01
        for (candidate, _) in observations {
            let line = plain(candidate.string)
            guard line.count >= wanted.count, let start = (0...(line.count - wanted.count)).first(where: { line[$0..<($0 + wanted.count)].map(\.0) == wanted }) else { continue }
            let range = line[start].1..<candidate.string.index(after: line[start + wanted.count - 1].1)
            guard let box = try candidate.boundingBox(for: range)?.boundingBox else { continue }
            let r = CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height)
            if r.minY >= below { return r }
        }
        throw Failure("“\(words)” isn't in the picture. It reads: \(observations.map(\.text.string).joined(separator: " | "))")
    }
}

// MARK: Drawing

func rounded(_ r: CGRect, _ radius: F) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
func put(_ c: CGContext, _ l: CTLine, x: F, baseline: F) {
    c.saveGState(); c.translateBy(x: x, y: baseline); c.scaleBy(x: 1, y: -1); c.textPosition = .zero; CTLineDraw(l, c); c.restoreGState()
}
func pen(_ c: CGContext, _ points: [CGPoint], width: F) {
    c.saveGState(); c.setStrokeColor(col(MARIGOLD)); c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round)
    c.addLines(between: points); c.strokePath(); c.restoreGState()
}
/// The icon's loop, drawn by hand: one and a bit turns, ending just outside where it started.
func circle(_ c: CGContext, _ r: CGRect, pen w: F, room: F) {
    let rx = r.width / 2 + w * (2.2 + room), ry = r.height / 2 + w * (1.9 + room * 0.5), tilt: F = -3 * .pi / 180
    pen(c, (0...220).map { i in
        let u = Double(i) / 220, th = -2.2 + u * 2 * .pi * 1.1
        let wobble = 1 + 0.03 * sin(2 * th + 1) + 0.018 * sin(3 * th + 1.7) + 0.07 * u
        let x = rx * F(cos(th) * wobble), y = ry * F(sin(th) * wobble)
        return CGPoint(x: r.midX + x * cos(tilt) - y * sin(tilt), y: r.midY + x * sin(tilt) + y * cos(tilt))
    }, width: w)
}
func underline(_ c: CGContext, _ r: CGRect, pen w: F) {
    pen(c, (0...60).map { i in
        let u = F(i) / 60
        return CGPoint(x: r.minX - w + (r.width + 2 * w) * u, y: r.maxY + w * 0.9 + sin(u * 7) * w * 0.35 - u * w * 0.5)
    }, width: w)
}
/// From the right of the old place, round and down to the right of the new one.
func arrow(_ c: CGContext, from a: CGRect, to b: CGRect, pen w: F) {
    let start = CGPoint(x: a.maxX + w * 3, y: a.midY), end = CGPoint(x: b.maxX + w * 3.2, y: b.midY + w * 0.4), bulge = max(start.x, end.x) + (b.midY - a.midY) * 1.1
    pen(c, (0...60).map { i in
        let u = F(i) / 60, v = 1 - u
        return CGPoint(x: v * v * v * start.x + 3 * v * v * u * bulge + 3 * v * u * u * bulge + u * u * u * end.x,
                       y: v * v * v * start.y + 3 * v * v * u * start.y + 3 * v * u * u * end.y + u * u * u * end.y)
    }, width: w)
    pen(c, [CGPoint(x: end.x + w * 3.4, y: end.y - w * 2.6), end, CGPoint(x: end.x + w * 3.2, y: end.y + w * 2.6)], width: w)
}
/// The app's stamp: an upper-case label inside a double border, tilted.
func stamp(_ c: CGContext, _ s: String, at p: CGPoint, size: F) {
    let kern = size * 0.14, font = atkinson(size, bold: true), l = text(s.uppercased(), font, col(PURPLE), kern: kern), tw = width(l) - kern
    let inner = CGRect(x: -(tw + size * 1.64) / 2, y: -size * 1.04, width: tw + size * 1.64, height: size * 2.08), outer = inner.insetBy(dx: -size * 0.2, dy: -size * 0.2)
    c.saveGState(); c.translateBy(x: p.x, y: p.y); c.rotate(by: -4 * .pi / 180)
    c.setFillColor(col(PAPER)); c.addPath(rounded(outer.insetBy(dx: -size * 0.14, dy: -size * 0.14), size * 0.45)); c.fillPath()
    c.setStrokeColor(col(PURPLE))
    c.setLineWidth(size * 0.136); c.addPath(rounded(inner, size * 0.27)); c.strokePath()
    c.setLineWidth(size * 0.09); c.addPath(rounded(outer, size * 0.36)); c.strokePath()
    put(c, l, x: -tw / 2, baseline: CTFontGetCapHeight(font) / 2)
    c.restoreGState()
}

func compose(_ sheet: Sheet, _ layout: Layout, from folder: URL, to out: URL) throws {
    guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(sheet.file + ".png") as CFURL, nil), let screen = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure("No \(sheet.file).png in \(folder.path)") }
    let W = layout.size.width, H = layout.size.height
    // No alpha channel: App Store Connect can refuse one.
    let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.translateBy(x: 0, y: H); c.scaleBy(x: 1, y: -1); c.interpolationQuality = .high
    c.setFillColor(col(PAPER)); c.fill(CGRect(origin: .zero, size: layout.size))
    c.setFillColor(col(RULE, 0.8))
    for y in stride(from: F(33), to: H, by: 66) { for x in stride(from: F(33), to: W, by: 66) { c.fillEllipse(in: CGRect(x: x - 2.2, y: y - 2.2, width: 4.4, height: 4.4)) } }

    let left = (W - layout.screenWidth) / 2
    var size = layout.headline
    while let widest = sheet.headline.map({ width(text($0, fraunces(size), col(INK))) }).max(), widest > layout.screenWidth { size -= 2 }
    for (i, line) in sheet.headline.enumerated() { put(c, text(line, fraunces(size), col(INK)), x: left, baseline: layout.top + F(i) * layout.leading) }
    put(c, text(sheet.line, atkinson(layout.sub), col(PENCIL)), x: left + 4, baseline: layout.top + F(sheet.headline.count - 1) * layout.leading + layout.sub * 1.8)

    let scale = layout.screenWidth / F(screen.width), frame = CGRect(x: left, y: layout.screenTop, width: layout.screenWidth, height: F(screen.height) * scale)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -14), blur: 60, color: col(INK, 0.22)); c.setFillColor(col(PAPER)); c.addPath(rounded(frame, layout.corner)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(rounded(frame, layout.corner)); c.clip()
    c.translateBy(x: frame.minX, y: frame.maxY); c.scaleBy(x: 1, y: -1); c.draw(screen, in: CGRect(origin: .zero, size: frame.size)); c.restoreGState()
    c.setStrokeColor(col(INK, 0.85)); c.setLineWidth(5); c.addPath(rounded(frame.insetBy(dx: -2.5, dy: -2.5), layout.corner + 2.5)); c.strokePath()

    let page = try Page(screen), w: F = layout.size.width > 2000 ? 9 : 11
    func place(_ r: CGRect) -> CGRect { CGRect(x: frame.minX + r.minX * scale, y: frame.minY + r.minY * scale, width: r.width * scale, height: r.height * scale) }
    for mark in sheet.marks {
        switch mark {
        case .circle(let words, let after, let nudge, let room): circle(c, place(try page.find(words, after: after)).offsetBy(dx: nudge * w, dy: 0), pen: w, room: room)
        case .underline(let words): underline(c, place(try page.find(words)), pen: w * 0.8)
        case .arrow(let from, let to): arrow(c, from: place(try page.find(from)), to: place(try page.find(to, after: from)), pen: w)
        case .stamp(let words, let heading): stamp(c, words, at: CGPoint(x: frame.maxX - 330, y: place(try page.find(heading, after: "analytics")).midY), size: 42)
        }
    }
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let file = out.appendingPathComponent(sheet.file + ".png")
    guard let d = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil), let image = c.makeImage() else { throw Failure("Can't write \(file.path)") }
    CGImageDestinationAddImage(d, image, nil)
    guard CGImageDestinationFinalize(d) else { throw Failure("Can't write \(file.path)") }
    print("wrote", file.lastPathComponent)
}

let arguments = CommandLine.arguments
guard arguments.count == 4, let layout = layouts[arguments[1]] else { print("compose iphone|ipad <shots folder> <out folder>"); exit(2) }
do { for sheet in arguments[1] == "ipad" ? ipad : iphone { try compose(sheet, layout, from: URL(fileURLWithPath: arguments[2]), to: URL(fileURLWithPath: arguments[3])) } }
catch { print(error); exit(1) }
