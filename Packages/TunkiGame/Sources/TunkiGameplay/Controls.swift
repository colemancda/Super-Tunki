import SpriteKit
import TunkiEngine

/// Sprites shared by every scene, loaded once.
@MainActor
enum Assets {
    static let resources = Bundle.module.resourceURL!.appendingPathComponent("Resources")
    static let library: TextureLibrary = {
        do { return try TextureLibrary(directory: resources.appendingPathComponent("Sprites")) }
        catch { fatalError("Could not load sprites: \(error)") }
    }()
}

/// Held keys -> InputState. macOS key codes: arrows 123-126, A 0, S 1, D 2, W 13, Z 6, X 7, C 8,
/// P 35, Return 36, Space 49, Esc 53, Shift 56 (tracked through flagsChanged).
@MainActor
final class Keyboard {
    private(set) var held = Set<UInt16>()

    func press(_ code: UInt16) { held.insert(code) }
    func release(_ code: UInt16) { held.remove(code) }
    func setShift(_ on: Bool) { if on { held.insert(56) } else { held.remove(56) } }
    func clear() { held.removeAll() }

    var state: InputState {
        func any(_ codes: UInt16...) -> Bool { codes.contains { held.contains($0) } }
        return InputState(left: any(123, 0), right: any(124, 2), up: any(126, 13), down: any(125, 1),
                          jump: any(49, 6, 126, 13), dash: any(56, 7, 8),
                          confirm: any(36, 49, 6), back: any(53, 35))
    }
}

/// Rising edges of an input stream (pressed this frame, not last frame).
struct Edges {
    var previous = InputState()

    mutating func next(_ input: InputState) -> InputState {
        defer { previous = input }
        return InputState(left: input.left && !previous.left, right: input.right && !previous.right,
                          up: input.up && !previous.up, down: input.down && !previous.down,
                          jump: input.jump && !previous.jump, dash: input.dash && !previous.dash,
                          confirm: input.confirm && !previous.confirm, back: input.back && !previous.back)
    }
}
