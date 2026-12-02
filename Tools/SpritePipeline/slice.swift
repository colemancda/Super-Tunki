// SpritePipeline: slice generated magenta-background sheets into game-ready frames.
//
// Usage:
//   swift Tools/SpritePipeline/slice.swift <manifest.json> [repoRoot=.]
//
// The manifest lists sprites. Each sprite comes from one source sheet and is either cut on a
// rows x cols grid ("grid"), split into figures by empty bands ("figures"), or cut from explicit
// rectangles ("rects"). Frames are keyed (magenta -> transparent), trimmed, scaled with high-quality
// resampling and padded onto one shared canvas per sprite (aligned bottom-centre or centre), so the
// animation never jitters. Output: <out>/<name>_<i>.png plus <out>/sprites.json, and a contact sheet
// for review at `contactSheet`.
//
// Sizes in the manifest are logical game pixels. Files are written at `pxPerUnit` pixels per
// logical pixel (default 4) so the full-resolution art stays sharp at any window size.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Manifest: Decodable {
    var out: String
    var pxPerUnit: Double?
    var contactSheet: String?   // review image path, relative to the repo root
    var sprites: [Entry]
}

struct Entry: Decodable {
    var name: String
    var src: String
    var grid: [Int]?            // [rows, cols]
    var figures: Bool?
    var rects: [[Int]]?         // [x, y, w, h] in source pixels, y from the top
    var frames: [Int]?          // subset (and order) of cells/figures/rects
    var height: Double?         // logical height of frame 0 (uniform scale)
    var width: Double?          // logical width of frame 0 (uniform scale)
    var scaleOf: String?        // reuse another sprite's source->output scale
    var size: [Double]?         // force every frame to exactly this logical size (tiles, plates)
    var align: String?          // "bottom" (default) or "center"
    var opaque: Bool?           // do not key (background plates)
    var flipX: Bool?
    var inset: [Int]?           // [x, y] source px cut off each side of every rect (tiles: skip ragged cell edges)
    var solid: Bool?            // tiles: fill holes and magenta-tinged edge pixels from neighbours, fully opaque
    var defringe: Int?          // extra passes that peel pink glow (magenta mixed into a soft edge) off the outline
    var wrapX: Int?             // make the crop seamless left-to-right: cross-fade this many source px of the right end into the left
    var wrapY: Int?             // same, top-to-bottom
    var cut: [Int]?             // [cols, rows]: after scaling to `size`, cut into this many equal frames (row-major from the top)
}

// MARK: - Bitmap helpers

struct Bitmap {
    var w: Int, h: Int, px: [UInt8]   // RGBA premultiplied
    init(w: Int, h: Int) { self.w = w; self.h = h; px = [UInt8](repeating: 0, count: w * h * 4) }
    func alpha(_ x: Int, _ y: Int) -> UInt8 { px[(y * w + x) * 4 + 3] }
}

func load(_ path: String) -> Bitmap {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("cannot read \(path)") }
    var b = Bitmap(w: img.width, h: img.height)
    b.px.withUnsafeMutableBytes { buf in
        let ctx = CGContext(data: buf.baseAddress, width: b.w, height: b.h, bitsPerComponent: 8, bytesPerRow: b.w * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: b.w, height: b.h))
    }
    return b
}

func cgImage(_ b: Bitmap) -> CGImage {
    var data = b.px
    return data.withUnsafeMutableBytes { buf in
        CGContext(data: buf.baseAddress, width: b.w, height: b.h, bitsPerComponent: 8, bytesPerRow: b.w * 4,
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    }
}

func savePNG(_ img: CGImage, _ path: String) {
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, img, nil)
    CGImageDestinationFinalize(d)
}

/// Magenta key: pure and dim "ghost" magenta plus pink fringe, while keeping orchids and purples.
func key(_ b: inout Bitmap) {
    for i in stride(from: 0, to: b.px.count, by: 4) {
        let r = Double(b.px[i]), g = Double(b.px[i + 1]), bl = Double(b.px[i + 2])
        if r > 80 && bl > 80 && abs(r - bl) < 80 && g < 0.45 * min(r, bl) {
            b.px[i] = 0; b.px[i + 1] = 0; b.px[i + 2] = 0; b.px[i + 3] = 0
        }
    }
    // Drop pinkish pixels touching transparency (anti-aliased fringe)
    let copy = b
    for y in 0..<b.h { for x in 0..<b.w where copy.alpha(x, y) > 0 {
        let i = (y * b.w + x) * 4
        let r = Double(copy.px[i]), g = Double(copy.px[i + 1]), bl = Double(copy.px[i + 2])
        guard r > 90 && bl > 90 && g < 0.7 * min(r, bl) else { continue }
        let touches = [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)].contains { p in
            p.0 < 0 || p.1 < 0 || p.0 >= b.w || p.1 >= b.h || copy.alpha(p.0, p.1) == 0
        }
        if touches { b.px[i] = 0; b.px[i + 1] = 0; b.px[i + 2] = 0; b.px[i + 3] = 0 }
    } }
}

/// Stronger fringe pass for glowing UI edges: peels pixels that lean pink (blue above green, red high)
/// from the outline, `passes` pixels deep. Opt-in per sprite because it would eat orchid edges.
func defringe(_ b: inout Bitmap, passes: Int) {
    // Salmon-pink glow (gold glow blended with the magenta key) becomes gold glow.
    for i in stride(from: 0, to: b.px.count, by: 4) where b.px[i + 3] > 0 {
        let r = Double(b.px[i]), g = Double(b.px[i + 1]), bl = Double(b.px[i + 2])
        if r > 170 && g < 0.72 * r && bl > 0.7 * g {
            b.px[i + 1] = UInt8(min(255, 0.8 * r)); b.px[i + 2] = UInt8(0.35 * r)
        }
    }
    for _ in 0..<passes {
        let copy = b
        for y in 0..<b.h { for x in 0..<b.w where copy.alpha(x, y) > 0 {
            let i = (y * b.w + x) * 4
            let r = Double(copy.px[i]), g = Double(copy.px[i + 1]), bl = Double(copy.px[i + 2])
            guard r > 120 && bl > g + 18 else { continue }
            let touches = [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)].contains { p in
                p.0 < 0 || p.1 < 0 || p.0 >= b.w || p.1 >= b.h || copy.alpha(p.0, p.1) == 0
            }
            if touches { b.px[i] = 0; b.px[i + 1] = 0; b.px[i + 2] = 0; b.px[i + 3] = 0 }
        } }
    }
}

struct Rect { var x: Int, y: Int, w: Int, h: Int }

/// Makes a tile fully opaque so neighbouring tiles butt together without seams: pixels that are see-through,
/// or magenta-tinged within 3 px of an edge, take the colour of the nearest good pixel in their row (then column).
func solidify(_ img: CGImage) -> CGImage {
    let w = img.width, h = img.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    func good(_ x: Int, _ y: Int) -> Bool {
        let i = (y * w + x) * 4
        guard px[i + 3] >= 250 else { return false }
        let edge = x < 3 || y < 3 || x >= w - 3 || y >= h - 3
        let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
        return !(edge && b > g + 12 && r > g + 12)
    }
    var ok = [Bool](repeating: false, count: w * h)
    for y in 0..<h { for x in 0..<w { ok[y * w + x] = good(x, y) } }
    func copy(_ from: Int, _ to: Int) { for k in 0..<3 { px[to * 4 + k] = px[from * 4 + k] }; px[to * 4 + 3] = 255 }
    var fixed = ok
    for y in 0..<h { for x in 0..<w where !ok[y * w + x] {          // nearest good pixel in the row
        for d in 1..<w {
            if x - d >= 0, ok[y * w + x - d] { copy(y * w + x - d, y * w + x); fixed[y * w + x] = true; break }
            if x + d < w, ok[y * w + x + d] { copy(y * w + x + d, y * w + x); fixed[y * w + x] = true; break }
        }
    } }
    for y in 0..<h { for x in 0..<w where !fixed[y * w + x] {       // whole row bad: take the column
        for d in 1..<h {
            if y - d >= 0, fixed[(y - d) * w + x] { copy((y - d) * w + x, y * w + x); break }
            if y + d < h, fixed[(y + d) * w + x] { copy((y + d) * w + x, y * w + x); break }
        }
    } }
    for i in 0..<(w * h) { px[i * 4 + 3] = 255 }
    return ctx.makeImage()!
}

/// Bounding box of opaque pixels inside r (ignores specks: needs >2 px per row/column).
func trim(_ b: Bitmap, _ r: Rect) -> Rect? {
    var x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
    for y in r.y..<(r.y + r.h) {
        var count = 0
        for x in r.x..<(r.x + r.w) where b.alpha(x, y) > 40 { count += 1 }
        if count > 2 { y0 = min(y0, y); y1 = max(y1, y) }
    }
    for x in r.x..<(r.x + r.w) {
        var count = 0
        for y in r.y..<(r.y + r.h) where b.alpha(x, y) > 40 { count += 1 }
        if count > 2 { x0 = min(x0, x); x1 = max(x1, x) }
    }
    guard x1 >= x0, y1 >= y0 else { return nil }
    return Rect(x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1)
}

func bands(_ occ: [Bool], minGap: Int, minSize: Int) -> [Range<Int>] {
    var out: [Range<Int>] = []; var start: Int?; var gap = 0
    for (i, o) in occ.enumerated() {
        if o { if start == nil { start = i }; gap = 0 }
        else if let s = start { gap += 1; if gap >= minGap { if i - gap + 1 - s >= minSize { out.append(s..<(i - gap + 1)) }; start = nil; gap = 0 } }
    }
    if let s = start, occ.count - gap - s >= minSize { out.append(s..<(occ.count - gap)) }
    return out
}

func figureRects(_ b: Bitmap) -> [Rect] {
    let rowOcc = (0..<b.h).map { y in (0..<b.w).reduce(0) { $0 + (b.alpha($1, y) > 40 ? 1 : 0) } > 2 }
    var out: [Rect] = []
    for rows in bands(rowOcc, minGap: 8, minSize: 24) {
        let colOcc = (0..<b.w).map { x in rows.reduce(0) { $0 + (b.alpha(x, $1) > 40 ? 1 : 0) } > 1 }
        for cols in bands(colOcc, minGap: 8, minSize: 24) {
            if let t = trim(b, Rect(x: cols.lowerBound, y: rows.lowerBound, w: cols.count, h: rows.count)) { out.append(t) }
        }
    }
    return out
}

/// Crop r out of b and make it seamless: the last `wx` columns (`wy` rows) fade into the first ones,
/// then are dropped, so the right edge continues straight into the left edge when repeated.
func wrapped(_ b: Bitmap, _ r: Rect, wx: Int, wy: Int) -> Bitmap {
    var crop = Bitmap(w: r.w, h: r.h)
    for y in 0..<r.h { for x in 0..<r.w { for k in 0..<4 { crop.px[(y * r.w + x) * 4 + k] = b.px[((r.y + y) * b.w + r.x + x) * 4 + k] } } }
    func blendX(_ src: Bitmap, _ n: Int) -> Bitmap {
        guard n > 0 else { return src }
        var out = Bitmap(w: src.w - n, h: src.h)
        for y in 0..<out.h { for x in 0..<out.w { for k in 0..<4 {
            let a = Double(src.px[(y * src.w + x) * 4 + k])
            guard x < n else { out.px[(y * out.w + x) * 4 + k] = UInt8(a); continue }
            let t = Double(x) / Double(n), b2 = Double(src.px[(y * src.w + out.w + x) * 4 + k])
            out.px[(y * out.w + x) * 4 + k] = UInt8((b2 * (1 - t) + a * t).rounded())
        } } }
        return out
    }
    func transpose(_ src: Bitmap) -> Bitmap {
        var out = Bitmap(w: src.h, h: src.w)
        for y in 0..<src.h { for x in 0..<src.w { for k in 0..<4 { out.px[(x * out.w + y) * 4 + k] = src.px[(y * src.w + x) * 4 + k] } } }
        return out
    }
    return transpose(blendX(transpose(blendX(crop, wx)), wy))
}

/// Crop r out of b and resample to (ow, oh) with high quality.
func resample(_ b: Bitmap, _ r: Rect, _ ow: Int, _ oh: Int, flip: Bool) -> CGImage {
    let src = cgImage(b).cropping(to: CGRect(x: r.x, y: r.y, width: r.w, height: r.h))!
    let ctx = CGContext(data: nil, width: max(1, ow), height: max(1, oh), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    if flip { ctx.translateBy(x: CGFloat(ow), y: 0); ctx.scaleBy(x: -1, y: 1) }
    ctx.draw(src, in: CGRect(x: 0, y: 0, width: ow, height: oh))
    return ctx.makeImage()!
}

// MARK: - Main

let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: slice <manifest.json> [repoRoot]"); exit(1) }
let root = args.count > 2 ? args[2] : FileManager.default.currentDirectoryPath
let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let ppu = manifest.pxPerUnit ?? 4
let outDir = root + "/" + manifest.out
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

var scales: [String: Double] = [:]               // source px -> output px
var index: [String: [String: Double]] = [:]
var contact: [(String, [CGImage])] = []
var cache: [String: Bitmap] = [:]

for e in manifest.sprites {
    var bmp: Bitmap
    if let c = cache[e.src + "\(e.opaque ?? false)"] { bmp = c } else {
        bmp = load(root + "/" + e.src)
        if e.opaque != true { key(&bmp) }
        if let passes = e.defringe { defringe(&bmp, passes: passes) }
        cache[e.src + "\(e.opaque ?? false)"] = bmp
    }

    // 1. source rectangles
    var rects: [Rect] = []
    if let g = e.grid {
        let rows = g[0], cols = g[1], cw = bmp.w / cols, ch = bmp.h / rows
        for r in 0..<rows { for c in 0..<cols {
            let cell = Rect(x: c * cw, y: r * ch, w: cw, h: ch)
            rects.append(trim(bmp, cell) ?? cell)
        } }
    } else if e.figures == true {
        rects = figureRects(bmp)
    } else if let rs = e.rects {
        rects = rs.map { r in
            let raw = Rect(x: r[0], y: r[1], w: r[2], h: r[3])
            return (e.opaque == true || e.size != nil) ? raw : (trim(bmp, raw) ?? raw)
        }
    }
    if let f = e.frames { rects = f.map { rects[$0] } }
    if let inset = e.inset {
        rects = rects.map { Rect(x: $0.x + inset[0], y: $0.y + inset[1], w: $0.w - 2 * inset[0], h: $0.h - 2 * inset[1]) }
    }
    guard !rects.isEmpty else { fatalError("\(e.name): no frames") }

    // 2. scale and canvas
    var images: [CGImage] = []
    var canvasW = 0, canvasH = 0
    if let s = e.size {
        let ow = Int((s[0] * ppu).rounded()), oh = Int((s[1] * ppu).rounded())
        images = rects.map { r in
            guard e.wrapX != nil || e.wrapY != nil else { return resample(bmp, r, ow, oh, flip: e.flipX == true) }
            let w = wrapped(bmp, r, wx: e.wrapX ?? 0, wy: e.wrapY ?? 0)
            return resample(w, Rect(x: 0, y: 0, w: w.w, h: w.h), ow, oh, flip: e.flipX == true)
        }
        if e.solid == true { images = images.map(solidify) }
        canvasW = ow; canvasH = oh
        if let cut = e.cut {
            let cw = ow / cut[0], ch = oh / cut[1]
            images = images.flatMap { img in
                (0..<cut[1]).flatMap { row in (0..<cut[0]).map { col in
                    img.cropping(to: CGRect(x: col * cw, y: row * ch, width: cw, height: ch))!
                } }
            }
            canvasW = cw; canvasH = ch
        }
    } else {
        let scale: Double
        if let ref = e.scaleOf { scale = scales[ref]! }
        else if let h = e.height { scale = h * ppu / Double(rects[0].h) }
        else if let w = e.width { scale = w * ppu / Double(rects[0].w) }
        else { scale = 1 }
        scales[e.name] = scale
        let sized = rects.map { r in (r, Int((Double(r.w) * scale).rounded()), Int((Double(r.h) * scale).rounded())) }
        // canvas in whole logical pixels, even, so the anchor sits on the pixel grid
        let unit = Int(ppu) * 2
        canvasW = ((sized.map(\.1).max()! + unit - 1) / unit) * unit
        canvasH = ((sized.map(\.2).max()! + unit - 1) / unit) * unit
        for (r, w, h) in sized {
            let fig = resample(bmp, r, w, h, flip: e.flipX == true)
            let ctx = CGContext(data: nil, width: canvasW, height: canvasH, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let x = (canvasW - w) / 2
            let y = e.align == "center" ? (canvasH - h) / 2 : 0      // CG origin is bottom-left
            ctx.draw(fig, in: CGRect(x: x, y: y, width: w, height: h))
            images.append(ctx.makeImage()!)
        }
    }
    for (i, img) in images.enumerated() { savePNG(img, "\(outDir)/\(e.name)_\(i).png") }
    index[e.name] = ["count": Double(images.count), "w": Double(canvasW) / ppu, "h": Double(canvasH) / ppu]
    contact.append((e.name, images))
    print("\(e.name): \(images.count) frames, \(Double(canvasW) / ppu)x\(Double(canvasH) / ppu) logical")
}

let json = try JSONSerialization.data(withJSONObject: index, options: [.prettyPrinted, .sortedKeys])
try json.write(to: URL(fileURLWithPath: outDir + "/sprites.json"))

// Contact sheet: one row per sprite (skip big plates), frames at 1 logical px = 2 px
let rowsToShow = contact.filter { ($0.1.first?.width ?? 0) <= Int(160 * ppu) }
let cellScale = 2.0 / ppu
let rowHeights = rowsToShow.map { Int(Double($0.1[0].height) * cellScale) + 6 }
let sheetW = rowsToShow.map { r in r.1.reduce(0) { $0 + Int(Double($1.width) * cellScale) + 4 } }.max() ?? 100
let sheetH = rowHeights.reduce(0, +)
let cs = CGContext(data: nil, width: max(sheetW, 100), height: max(sheetH, 10), bitsPerComponent: 8, bytesPerRow: 0,
                   space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
cs.setFillColor(CGColor(red: 0.55, green: 0.6, blue: 0.65, alpha: 1)); cs.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))
var cy = sheetH
for (i, row) in rowsToShow.enumerated() {
    cy -= rowHeights[i]
    var cx = 0
    for img in row.1 {
        let w = Double(img.width) * cellScale, h = Double(img.height) * cellScale
        cs.setFillColor(CGColor(red: 0.62, green: 0.67, blue: 0.72, alpha: 1)); cs.fill(CGRect(x: Double(cx), y: Double(cy + 3), width: w, height: h))
        cs.draw(img, in: CGRect(x: Double(cx), y: Double(cy + 3), width: w, height: h))
        cx += Int(w) + 4
    }
}
savePNG(cs.makeImage()!, root + "/" + (manifest.contactSheet ?? "contact_sheet.png"))
print("wrote \(index.count) sprites to \(manifest.out)")
