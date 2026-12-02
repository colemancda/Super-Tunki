// Play-test window for macOS.
//
//   swift run TunkiMac                       play (keyboard or game controller), starting at the title
//   swift run TunkiMac --shot out.png:COLUMN:FRAMES[:INPUT[:SUN]] [--shot ...]
//       renders headless screenshots: Tunki is placed on the ground at COLUMN, the game runs
//       FRAMES fixed steps (120 per second) holding INPUT (e.g. right+jump), then one frame is saved.
//       SUN pre-fills the Solar Meter (0-100).
//   swift run TunkiMac --title out.png[:menu|:controls]   the title screen, its menu or the Controls panel
//   swift run TunkiMac --pause out.png:COLUMN               the pause menu over the level

import AppKit
import Metal
import SpriteKit
import TunkiEngine
import TunkiGameplay

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let size = NSSize(width: 1440, height: 810)
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Super Tunki: Land of the Sun"
        window.contentAspectRatio = size
        let view = SKView(frame: NSRect(origin: .zero, size: size))
        view.ignoresSiblingOrder = true
        view.preferredFramesPerSecond = 120
        view.showsFPS = true
        view.showsNodeCount = true
        view.presentScene(TitleScene())
        window.contentView = view
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view.scene)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

/// Builds the scene for one `--shot`, `--title` or `--pause` spec.
@MainActor
func makeShotScene(_ mode: String, _ spec: String) throws -> (SKScene, String) {
    let parts = spec.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
    switch mode {
    case "--title":
        let scene = TitleScene()
        scene.manualStepping = true
        let page = parts.count > 1 ? parts[1] : ""
        if page == "menu" || page == "controls" {
            scene.simulate(frames: 2, input: InputState(confirm: true))
            scene.simulate(frames: 30, input: InputState())
        }
        if page == "controls" {
            scene.simulate(frames: 2, input: InputState(down: true))
            scene.simulate(frames: 2, input: InputState())
            scene.simulate(frames: 2, input: InputState(confirm: true))
            scene.simulate(frames: 40, input: InputState())
        }
        return (scene, parts[0])
    case "--pause":
        guard parts.count >= 2, let column = Int(parts[1]) else { fatalError("--pause expects path:column") }
        let scene = try GameScene()
        scene.manualStepping = true
        scene.warp(toColumn: column)
        scene.grant(coins: 23, sun: 60)
        scene.simulate(frames: 30, input: InputState())
        scene.setPaused(true)
        scene.simulate(frames: 2, input: InputState())
        return (scene, parts[0])
    default:
        guard parts.count >= 3, let column = Int(parts[1]), let frames = Int(parts[2]) else {
            fatalError("--shot expects path:column:frames[:input[:sun]], got \(spec)")
        }
        let scene = try GameScene()
        scene.manualStepping = true
        scene.warp(toColumn: column)
        if parts.count > 4, let sun = Int(parts[4]) { scene.grant(coins: sun / 5, sun: sun) }
        scene.simulate(frames: 30, input: InputState())                  // settle on the ground
        scene.simulate(frames: frames, input: InputState(script: parts.count > 3 ? parts[3] : ""))
        return (scene, parts[0])
    }
}

/// Renders a scene offscreen with SKRenderer and writes a PNG (no window needed).
@MainActor
func renderShot(_ scene: SKScene, to path: String) {
    let width = 1920, height = 1080
    guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { fatalError("No Metal device") }
    let renderer = SKRenderer(device: device)
    scene.isPaused = false
    renderer.scene = scene
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .shared
    let texture = device.makeTexture(descriptor: descriptor)!
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
    pass.colorAttachments[0].storeAction = .store
    // Several passes so SKActions (fades, banners) and textures settle before the frame we keep.
    for t in stride(from: 1.0, through: 1.6, by: 0.1) {
        let commands = queue.makeCommandBuffer()!
        renderer.update(atTime: t)
        renderer.render(withViewport: CGRect(x: 0, y: 0, width: width, height: height), commandBuffer: commands,
                        renderPassDescriptor: pass)
        commands.commit()
        commands.waitUntilCompleted()
    }
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    let image = context.makeImage()!
    let url = URL(fileURLWithPath: path)
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    print("wrote \(url.path)")
}

let arguments = CommandLine.arguments
/// `--autoplay SECONDS`: lets the bot play the level headless and reports how far it got.
if let i = arguments.firstIndex(of: "--autoplay") {
    let seconds = i + 1 < arguments.count ? Int(arguments[i + 1]) ?? 180 : 180
    MainActor.assumeIsolated {
        let scene = try! GameScene()
        scene.manualStepping = true
        var furthest = 0
        for second in 1...seconds {
            for f in 0..<120 {
                scene.simulate(frames: 1, input: scene.autopilot())
                if ProcessInfo.processInfo.environment["TRACE"] != nil, f % 15 == 0, second <= Int(ProcessInfo.processInfo.environment["TRACE"]!) ?? 30 { print(second, scene.debugLine) }
            }
            furthest = max(furthest, scene.playerColumn)
            if second % 10 == 0 || scene.isCleared { print("t=\(second)s column \(scene.playerColumn) furthest \(furthest)") }
            if scene.isCleared { print("CLEARED in \(second)s"); exit(0) }
        }
        print("NOT CLEARED, furthest column \(furthest)")
        exit(1)
    }
}

let shotModes: Set<String> = ["--shot", "--title", "--pause"]
let shots = arguments.indices.filter { shotModes.contains(arguments[$0]) && $0 + 1 < arguments.count }
    .map { (arguments[$0], arguments[$0 + 1]) }
if !shots.isEmpty {
    MainActor.assumeIsolated {
        do {
            for (mode, spec) in shots {
                let (scene, path) = try makeShotScene(mode, spec)
                renderShot(scene, to: path)
            }
        } catch { fatalError("\(error)") }
    }
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}
