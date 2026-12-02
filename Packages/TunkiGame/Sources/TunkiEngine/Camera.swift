import SpriteKit

/// Platformer camera: smooth follow with look-ahead in the facing direction, vertical follow that
/// waits for landings (so jumps don't bob the screen), and clamping to the level bounds.
public struct CameraRig: Sendable {
    public var position: CGPoint
    public var viewSize: CGSize
    public var bounds: CGRect
    public var lookAhead: CGFloat = 44
    public var verticalOffset: CGFloat = 36
    private var look: CGFloat = 0

    public init(position: CGPoint, viewSize: CGSize, bounds: CGRect) {
        self.position = position
        self.viewSize = viewSize
        self.bounds = bounds
        clamp()
    }

    public mutating func update(target: CGPoint, facing: CGFloat, grounded: Bool, dt: CGFloat) {
        look += (facing * lookAhead - look) * min(1, dt * 2.5)
        position.x += (target.x + look - position.x) * min(1, dt * 7)
        let targetY = target.y + verticalOffset
        if grounded || abs(targetY - position.y) > 70 {
            position.y += (targetY - position.y) * min(1, dt * 4)
        }
        clamp()
    }

    public mutating func snap(to target: CGPoint, facing: CGFloat) {
        look = facing * lookAhead
        position = CGPoint(x: target.x + look, y: target.y + verticalOffset)
        clamp()
    }

    private mutating func clamp() {
        let halfW = viewSize.width / 2, halfH = viewSize.height / 2
        position.x = bounds.width <= viewSize.width ? bounds.midX : min(max(position.x, bounds.minX + halfW), bounds.maxX - halfW)
        position.y = bounds.height <= viewSize.height ? bounds.minY + halfH : min(max(position.y, bounds.minY + halfH), bounds.maxY - halfH)
    }
}

/// A background or foreground layer that moves at `factor` of the camera's motion (0 = fixed to
/// the screen like the sky, 1 = moves with the world). With `wrapWidth`, children laid out at
/// -wrapWidth, 0 and +wrapWidth repeat forever. `drift` scrolls on its own (clouds, mist).
@MainActor
public final class ParallaxLayer: SKNode {
    public let factor: CGVector
    public let drift: CGFloat
    public let wrapWidth: CGFloat
    private var driftOffset: CGFloat = 0

    public init(factor: CGVector, drift: CGFloat = 0, wrapWidth: CGFloat = 0) {
        self.factor = factor
        self.drift = drift
        self.wrapWidth = wrapWidth
        super.init()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func update(camera: CGPoint, dt: CGFloat) {
        driftOffset += drift * dt
        var x = camera.x * (1 - factor.dx) + driftOffset
        let y = camera.y * (1 - factor.dy)
        if wrapWidth > 0 {
            x += ((camera.x - x) / wrapWidth).rounded(.down) * wrapWidth
        }
        // Snap to quarter logical pixels (one screen pixel at 4x) so slow layers don't shimmer.
        position = CGPoint(x: (x * 4).rounded() / 4, y: (y * 4).rounded() / 4)
    }
}
