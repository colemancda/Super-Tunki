// SpritePipeline prototype: turn a generated "pseudo pixel art" sheet into true low-res sprites.
//
// Usage:
//   swift Tools/SpritePipeline/pixelize.swift <input.png> <outDir> [targetHeight=28] [colors=16] [previewScale=8]
//
// Steps: magenta key -> split figures by empty rows/columns -> one global scale so the first
// figure (idle) is `targetHeight` px tall -> mode-downsample (majority color per block, never an
// average) -> k-means palette -> place each frame bottom-centered in equal cells -> write the 1x
// sheet, single frames and an enlarged nearest-neighbour preview.

import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct RGBA: Hashable { var r: UInt8, g: UInt8, b: UInt8, a: UInt8 }
let clear = RGBA(r: 0, g: 0, b: 0, a: 0)

struct Bitmap {
    var w: Int, h: Int, px: [RGBA]
    init(w: Int, h: Int, fill: RGBA = clear) { self.w = w; self.h = h; px = Array(repeating: fill, count: w * h) }
    subscript(x: Int, y: Int) -> RGBA { get { px[y * w + x] } set { px[y * w + x] = newValue } }
}

func load(_ path: String) -> Bitmap {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("cannot read \(path)") }
    var bmp = Bitmap(w: img.width, h: img.height)
    bmp.px.withUnsafeMutableBytes { buf in
        let ctx = CGContext(data: buf.baseAddress, width: img.width, height: img.height, bitsPerComponent: 8,
                            bytesPerRow: img.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    }
    return bmp
}

func save(_ bmp: Bitmap, _ path: String, scale: Int = 1) {
    var out = Bitmap(w: bmp.w * scale, h: bmp.h * scale)
    for y in 0..<out.h { for x in 0..<out.w { out[x, y] = bmp[x / scale, y / scale] } }
    var data = out.px
    let img = data.withUnsafeMutableBytes { buf -> CGImage in
        let ctx = CGContext(data: buf.baseAddress, width: out.w, height: out.h, bitsPerComponent: 8,
                            bytesPerRow: out.w * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

// MARK: - 1. Key out magenta
func isKey(_ c: RGBA) -> Bool {
    let r = Int(c.r), g = Int(c.g), b = Int(c.b)
    return r > 150 && b > 150 && g < 140 && abs(r - b) < 90 && (r - g) > 70
}

// MARK: - 2. Split figures (rows by empty bands, then columns inside each band)
func bands(_ occupied: [Bool], minGap: Int, minSize: Int) -> [Range<Int>] {
    var result: [Range<Int>] = []; var start: Int? = nil; var gap = 0
    for (i, o) in occupied.enumerated() {
        if o { if start == nil { start = i }; gap = 0 }
        else if let s = start { gap += 1; if gap >= minGap { if i - gap + 1 - s >= minSize { result.append(s..<(i - gap + 1)) }; start = nil; gap = 0 } }
    }
    if let s = start, occupied.count - gap - s >= minSize { result.append(s..<(occupied.count - gap)) }
    return result
}

struct Box { var x: Range<Int>; var y: Range<Int> }

func figures(_ mask: [Bool], w: Int, h: Int) -> [Box] {
    let rowOcc = (0..<h).map { y in (0..<w).reduce(0) { $0 + (mask[y * w + $1] ? 1 : 0) } > 2 }
    var boxes: [Box] = []
    for rows in bands(rowOcc, minGap: 6, minSize: 20) {
        let colOcc = (0..<w).map { x in rows.reduce(0) { $0 + (mask[$1 * w + x] ? 1 : 0) } > 1 }
        for cols in bands(colOcc, minGap: 6, minSize: 20) {
            // tighten vertically inside this column range
            let ys = rows.filter { y in cols.contains { mask[y * w + $0] } }
            guard let y0 = ys.first, let y1 = ys.last else { continue }
            boxes.append(Box(x: cols, y: y0..<(y1 + 1)))
        }
    }
    return boxes
}

// MARK: - 3. Mode downsample
func bin(_ c: RGBA) -> RGBA { RGBA(r: c.r & 0xF0 | 0x08, g: c.g & 0xF0 | 0x08, b: c.b & 0xF0 | 0x08, a: 255) }

func downsample(_ src: Bitmap, mask: [Bool], box: Box, scale s: Double) -> Bitmap {
    let ow = max(1, Int((Double(box.x.count) * s).rounded())), oh = max(1, Int((Double(box.y.count) * s).rounded()))
    var out = Bitmap(w: ow, h: oh)
    for oy in 0..<oh { for ox in 0..<ow {
        let sx0 = box.x.lowerBound + Int(Double(ox) / s), sx1 = min(box.x.upperBound, box.x.lowerBound + Int(Double(ox + 1) / s))
        let sy0 = box.y.lowerBound + Int(Double(oy) / s), sy1 = min(box.y.upperBound, box.y.lowerBound + Int(Double(oy + 1) / s))
        var counts: [RGBA: Int] = [:]; var transparent = 0; var total = 0
        for y in sy0..<max(sy0 + 1, sy1) { for x in sx0..<max(sx0 + 1, sx1) {
            total += 1
            if !mask[y * src.w + x] { transparent += 1 } else { counts[bin(src[x, y]), default: 0] += 1 }
        } }
        if transparent * 2 > total { continue }
        out[ox, oy] = counts.max { $0.value < $1.value }!.key
    } }
    return out
}

// MARK: - 4. Palette (k-means, deterministic init)
func dist(_ a: RGBA, _ b: RGBA) -> Int {
    let dr = Int(a.r) - Int(b.r), dg = Int(a.g) - Int(b.g), db = Int(a.b) - Int(b.b)
    return 2 * dr * dr + 4 * dg * dg + 3 * db * db
}

func palette(_ colors: [RGBA], k: Int) -> [RGBA] {
    let uniq = Array(Set(colors)).sorted { ($0.r, $0.g, $0.b) < ($1.r, $1.g, $1.b) }
    if uniq.count <= k { return uniq }
    // farthest-point init
    var centers = [uniq[0]]
    while centers.count < k { centers.append(uniq.max { a, b in centers.map { dist($0, a) }.min()! < centers.map { dist($0, b) }.min()! }!) }
    for _ in 0..<12 {
        var sums = Array(repeating: (0, 0, 0, 0), count: k)
        for c in colors {
            let i = centers.indices.min { dist(centers[$0], c) < dist(centers[$1], c) }!
            sums[i].0 += Int(c.r); sums[i].1 += Int(c.g); sums[i].2 += Int(c.b); sums[i].3 += 1
        }
        for i in 0..<k where sums[i].3 > 0 {
            centers[i] = RGBA(r: UInt8(sums[i].0 / sums[i].3), g: UInt8(sums[i].1 / sums[i].3), b: UInt8(sums[i].2 / sums[i].3), a: 255)
        }
    }
    return centers
}

// MARK: - 5. Remove single orphan pixels (no 4-neighbour of the same color and mostly transparent around)
func cleanOrphans(_ f: inout Bitmap) {
    let copy = f
    for y in 0..<f.h { for x in 0..<f.w where copy[x, y].a > 0 {
        let n = [(x-1,y),(x+1,y),(x,y-1),(x,y+1)].filter { $0.0 >= 0 && $0.1 >= 0 && $0.0 < f.w && $0.1 < f.h && copy[$0.0, $0.1].a > 0 }
        if n.count <= 1 { f[x, y] = clear }
    } }
}

// MARK: - Main
let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: pixelize <input.png> <outDir> [targetHeight] [colors] [previewScale]"); exit(1) }
let input = args[1], outDir = args[2]
let targetHeight = args.count > 3 ? Int(args[3])! : 28
let k = args.count > 4 ? Int(args[4])! : 16
let previewScale = args.count > 5 ? Int(args[5])! : 8
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let src = load(input)
let mask = src.px.map { !isKey($0) && $0.a > 0 }
let boxes = figures(mask, w: src.w, h: src.h)
guard let idle = boxes.first else { fatalError("no figures found") }
let s = Double(targetHeight) / Double(idle.y.count)
print("figures: \(boxes.count), source idle height \(idle.y.count)px -> scale \(String(format: "%.4f", s)) (1 sprite px = \(String(format: "%.1f", 1 / s)) source px)")

var frames = boxes.map { downsample(src, mask: mask, box: $0, scale: s) }
let pal = palette(frames.flatMap { $0.px.filter { $0.a > 0 } }, k: k)
for i in frames.indices {
    for p in frames[i].px.indices where frames[i].px[p].a > 0 {
        let c = frames[i].px[p]; frames[i].px[p] = pal.min { dist($0, c) < dist($1, c) }!
    }
    cleanOrphans(&frames[i])
}

// equal cells, multiple of 8, frames bottom-centered
func up8(_ v: Int) -> Int { (v + 7) / 8 * 8 }
let cellW = up8(frames.map(\.w).max()! + 2), cellH = up8(frames.map(\.h).max()! + 2)
let cols = 4, rows = (frames.count + cols - 1) / cols
var sheet = Bitmap(w: cellW * cols, h: cellH * rows)
for (i, f) in frames.enumerated() {
    let cx = (i % cols) * cellW + (cellW - f.w) / 2, cy = (i / cols) * cellH + (cellH - f.h - 1)
    var cell = Bitmap(w: cellW, h: cellH)
    for y in 0..<f.h { for x in 0..<f.w where f[x, y].a > 0 {
        sheet[cx + x, cy + y] = f[x, y]
        cell[(cellW - f.w) / 2 + x, cellH - f.h - 1 + y] = f[x, y]
    } }
    save(cell, "\(outDir)/frame_\(String(format: "%02d", i)).png")
}
save(sheet, "\(outDir)/sheet_1x.png")

// preview on a neutral background with a faint cell grid
var preview = sheet
for y in 0..<preview.h { for x in 0..<preview.w where preview[x, y].a == 0 {
    preview[x, y] = (x % cellW == 0 || y % cellH == 0) ? RGBA(r: 200, g: 200, b: 210, a: 255) : RGBA(r: 235, g: 238, b: 242, a: 255)
} }
save(preview, "\(outDir)/sheet_preview_\(previewScale)x.png", scale: previewScale)

print("frames: \(frames.map { "\($0.w)x\($0.h)" }.joined(separator: " "))")
print("cell: \(cellW)x\(cellH), sheet: \(sheet.w)x\(sheet.h), palette: \(pal.count) colors")
