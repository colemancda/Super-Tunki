import SpriteKit
import ImageIO

/// A frame sequence with its playback rate. Frames share one logical `size`.
public struct AnimationClip {
    public let name: String
    public let frames: [SKTexture]
    public let fps: Double
    public let loops: Bool
    public let size: CGSize

    public init(name: String, frames: [SKTexture], fps: Double, loops: Bool, size: CGSize) {
        self.name = name
        self.frames = frames
        self.fps = fps
        self.loops = loops
        self.size = size
    }

    public var duration: Double { Double(frames.count) / fps }
}

/// Loads sprites written by `Tools/SpritePipeline/slice.swift`: `<name>_<i>.png` plus `sprites.json`
/// with each sprite's frame count and logical size.
@MainActor
public final class TextureLibrary {
    private struct Entry: Decodable { let count: Double; let w: Double; let h: Double }

    private let directory: URL
    private let entries: [String: Entry]
    private var cache: [String: [SKTexture]] = [:]

    public init(directory: URL) throws {
        self.directory = directory
        entries = try JSONDecoder().decode([String: Entry].self,
                                           from: Data(contentsOf: directory.appendingPathComponent("sprites.json")))
    }

    public func frames(_ name: String) -> [SKTexture] {
        if let cached = cache[name] { return cached }
        guard let entry = entries[name] else { fatalError("Unknown sprite '\(name)'") }
        let textures = (0..<Int(entry.count)).map { i -> SKTexture in
            let url = directory.appendingPathComponent("\(name)_\(i).png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { fatalError("Missing \(url.path)") }
            let texture = SKTexture(cgImage: image)
            texture.filteringMode = .linear     // high-res art drawn smaller: smooth, not nearest
            return texture
        }
        cache[name] = textures
        return textures
    }

    public func texture(_ name: String, frame: Int = 0) -> SKTexture { frames(name)[frame] }

    public func size(_ name: String) -> CGSize {
        guard let entry = entries[name] else { fatalError("Unknown sprite '\(name)'") }
        return CGSize(width: entry.w, height: entry.h)
    }

    public func frameCount(_ name: String) -> Int { Int(entries[name]?.count ?? 0) }

    /// A clip from a sprite, optionally a subset of its frames in a given order.
    public func clip(_ name: String, fps: Double, loops: Bool = true, frames subset: [Int]? = nil) -> AnimationClip {
        let all = frames(name)
        let chosen = subset.map { $0.map { all[$0] } } ?? all
        let label = subset.map { "\(name)\($0)" } ?? name
        return AnimationClip(name: label, frames: chosen, fps: fps, loops: loops, size: size(name))
    }
}

/// Plays clips on a sprite node.
@MainActor
public final class SpriteAnimator {
    public let sprite: SKSpriteNode
    public private(set) var clip: AnimationClip?
    private var time: Double = 0

    public init(sprite: SKSpriteNode) {
        self.sprite = sprite
    }

    /// Switches clip; playing the clip that is already running does nothing unless `restart`.
    public func play(_ clip: AnimationClip, restart: Bool = false) {
        if !restart, self.clip?.name == clip.name { return }
        self.clip = clip
        time = 0
        sprite.size = clip.size
        sprite.texture = clip.frames.first
    }

    public func update(_ dt: Double) {
        guard let clip, !clip.frames.isEmpty else { return }
        time += dt
        var index = Int(time * clip.fps)
        index = clip.loops ? index % clip.frames.count : min(index, clip.frames.count - 1)
        sprite.texture = clip.frames[index]
    }

    public var isFinished: Bool {
        guard let clip else { return true }
        return !clip.loops && time >= clip.duration
    }
}
