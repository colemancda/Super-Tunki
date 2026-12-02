import SpriteKit
import TunkiEngine

// MARK: - Enemies

/// Shared enemy behaviour: a body, an animator, and a defeat sequence (stun, then fade out).
@MainActor
class Enemy {
    let node = SKSpriteNode()
    let animator: SpriteAnimator
    var body: Body
    var facing: CGFloat = -1
    private(set) var defeated = false
    var removed = false
    private var defeatTime = 0.0
    private let defeatClip: AnimationClip

    init(body: Body, defeatClip: AnimationClip) {
        self.body = body
        self.defeatClip = defeatClip
        animator = SpriteAnimator(sprite: node)
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.zPosition = 15
    }

    var hitbox: CGRect { body.frame }

    func update(dt: CGFloat, grid: TileGrid, player: Player) {
        if defeated {
            defeatTime += Double(dt)
            fallAfterDefeat(dt: dt)
            animator.update(Double(dt))
            if defeatTime > 0.9 { node.alpha = max(0, 1 - CGFloat(defeatTime - 0.9) * 3) }
            if defeatTime > 1.3 { removed = true }
        } else {
            think(dt: dt, grid: grid, player: player)
            animator.update(Double(dt))
        }
        node.position = CGPoint(x: (body.position.x * 4).rounded() / 4, y: (body.position.y * 4).rounded() / 4 - 1)
        node.xScale = facing   // all art faces right
    }

    func think(dt: CGFloat, grid: TileGrid, player: Player) {}
    func fallAfterDefeat(dt: CGFloat) {}

    func defeat() {
        guard !defeated else { return }
        defeated = true
        body.velocity = .zero
        animator.play(defeatClip, restart: true)
        node.run(.sequence([.scaleY(to: 0.7, duration: 0.06), .scaleY(to: 1, duration: 0.12)]))
    }
}

/// Poison dart frog: sits, puffs its throat, hops toward Tunki when he is close.
final class Frog: Enemy {
    private let idle, hopUp, hopDown: AnimationClip
    private var timer = Double.random(in: 0.6...1.6)

    init(library: TextureLibrary, position: CGPoint) {
        idle = library.clip("frog_idle", fps: 4)
        hopUp = library.clip("frog_hop", fps: 1, frames: [0])
        hopDown = library.clip("frog_hop", fps: 1, frames: [1])
        super.init(body: Body(position: position, size: CGSize(width: 14, height: 10)),
                   defeatClip: library.clip("frog_stun", fps: 8, loops: false))
        animator.play(idle)
    }

    override func think(dt: CGFloat, grid: TileGrid, player: Player) {
        body.velocity.dy = max(body.velocity.dy - Tuning.gravity * dt, -Tuning.maxFall)
        if body.onGround {
            body.velocity.dx = 0
            timer -= Double(dt)
            let dx = player.body.position.x - body.position.x
            if timer <= 0 {
                timer = Double.random(in: 1.2...2.0)
                if abs(dx) < 140 { facing = dx < 0 ? -1 : 1 }
                if KinematicPhysics.hasFloorAhead(body, in: grid, direction: facing) {
                    body.velocity = CGVector(dx: facing * 55, dy: 250)
                }
            }
        }
        KinematicPhysics.step(&body, in: grid, dt: dt)
        if body.onGround { animator.play(idle) }
        else { animator.play(body.velocity.dy > 0 ? hopUp : hopDown) }
    }

    override func fallAfterDefeat(dt: CGFloat) {}
}

/// Jaguar cub: prowls back and forth, turns at walls and ledges, speeds up when it sees Tunki.
final class Jaguar: Enemy {
    private let prowl: AnimationClip

    init(library: TextureLibrary, position: CGPoint) {
        prowl = library.clip("jaguar_prowl", fps: 10)
        super.init(body: Body(position: position, size: CGSize(width: 24, height: 16)),
                   defeatClip: library.clip("jaguar_stun", fps: 6, loops: false))
        animator.play(prowl)
    }

    override func think(dt: CGFloat, grid: TileGrid, player: Player) {
        let dx = player.body.position.x - body.position.x
        let sees = abs(dx) < 110 && abs(player.body.position.y - body.position.y) < 24 && (dx < 0) == (facing < 0)
        body.velocity.dx = facing * (sees ? 78 : 34)
        body.velocity.dy = max(body.velocity.dy - Tuning.gravity * dt, -Tuning.maxFall)
        if body.onGround, !KinematicPhysics.hasFloorAhead(body, in: grid, direction: facing) { facing = -facing }
        KinematicPhysics.step(&body, in: grid, dt: dt)
        if body.hitWall != 0 { facing = -facing }
        animator.update(sees ? Double(dt) * 0.6 : 0)   // faster stride when chasing
    }
}

/// Toucan: flies a lazy figure around its perch point; bounced Toucans tumble out of the sky.
final class Toucan: Enemy {
    private let anchor: CGPoint
    private var time = Double.random(in: 0...6)

    init(library: TextureLibrary, position: CGPoint) {
        anchor = position
        super.init(body: Body(position: position, size: CGSize(width: 20, height: 14)),
                   defeatClip: library.clip("toucan_hit", fps: 7, loops: false))
        animator.play(library.clip("toucan_fly", fps: 12))
    }

    override func think(dt: CGFloat, grid: TileGrid, player: Player) {
        time += Double(dt)
        let x = anchor.x + CGFloat(sin(time * 0.7)) * 72
        let y = anchor.y + CGFloat(sin(time * 2.1)) * 10
        facing = cos(time * 0.7) >= 0 ? 1 : -1
        body.position = CGPoint(x: x, y: y)
    }

    override func fallAfterDefeat(dt: CGFloat) {
        body.velocity.dy -= Tuning.gravity * 0.6 * dt
        body.position.y += body.velocity.dy * dt
    }
}

// MARK: - Pickups and world objects

@MainActor
final class Coin {
    let node = SKSpriteNode()
    let animator: SpriteAnimator
    let center: CGPoint
    var collected = false

    init(library: TextureLibrary, center: CGPoint, phase: Double) {
        self.center = center
        animator = SpriteAnimator(sprite: node)
        animator.play(library.clip("coin", fps: 10))
        animator.update(phase)
        node.position = center
        node.zPosition = 12
    }

    func collect() {
        collected = true
        node.run(.sequence([.group([.moveBy(x: 0, y: 14, duration: 0.25), .fadeOut(withDuration: 0.25),
                                    .scale(to: 1.4, duration: 0.25)]), .removeFromParent()]))
    }
}

/// Cracked stone (X) or shadow-vines (V): solid until Crest-Dash breaks or burns them.
@MainActor
final class Breakable {
    enum Kind { case crackedBlock, shadowVines }
    let kind: Kind
    let node: SKSpriteNode
    let animator: SpriteAnimator?
    let cells: [(Int, Int)]
    let rect: CGRect
    var broken = false

    init(kind: Kind, library: TextureLibrary, column: Int, row: Int, tileSize: CGFloat) {
        self.kind = kind
        switch kind {
        case .crackedBlock:
            node = SKSpriteNode(texture: library.texture("tile_crack"), size: CGSize(width: tileSize, height: tileSize))
            node.anchorPoint = .zero
            node.position = CGPoint(x: CGFloat(column) * tileSize, y: CGFloat(row) * tileSize)
            animator = nil
            cells = [(column, row)]
            rect = CGRect(x: node.position.x, y: node.position.y, width: tileSize, height: tileSize)
        case .shadowVines:
            node = SKSpriteNode()
            node.anchorPoint = CGPoint(x: 0.5, y: 0)
            node.position = CGPoint(x: (CGFloat(column) + 0.5) * tileSize, y: CGFloat(row) * tileSize)
            let anim = SpriteAnimator(sprite: node)
            anim.play(library.clip("vines", fps: 3, frames: [0, 1]))
            animator = anim
            cells = (row..<(row + 3)).map { (column, $0) }
            rect = CGRect(x: CGFloat(column) * tileSize, y: CGFloat(row) * tileSize, width: tileSize, height: tileSize * 3)
        }
        node.zPosition = 14
    }

    func breakApart(library: TextureLibrary) {
        broken = true
        switch kind {
        case .crackedBlock:
            for i in 0..<4 {   // four tumbling chunks
                let chunk = SKSpriteNode(texture: library.texture("tile_crack"), size: CGSize(width: 8, height: 8))
                chunk.position = CGPoint(x: rect.midX + (i % 2 == 0 ? -4 : 4), y: rect.midY + (i < 2 ? 4 : -4))
                chunk.zPosition = 30
                node.parent?.addChild(chunk)
                let dx = CGFloat(i % 2 == 0 ? -1 : 1) * CGFloat.random(in: 30...60)
                chunk.run(.sequence([.group([.moveBy(x: dx, y: -70, duration: 0.6), .rotate(byAngle: dx / 20, duration: 0.6),
                                             .fadeOut(withDuration: 0.6)]), .removeFromParent()]))
            }
            node.removeFromParent()
        case .shadowVines:
            animator?.play(library.clip("vines", fps: 11, loops: false, frames: [2, 3, 4, 5, 6, 7]))
            node.run(.sequence([.wait(forDuration: 0.6), .fadeOut(withDuration: 0.25), .removeFromParent()]))
        }
    }
}

/// Giant Victoria amazonica lily pad: lands Tunki and bounces him high.
@MainActor
final class LilyPad {
    let node: SKSpriteNode
    let top: CGFloat
    let span: ClosedRange<CGFloat>

    init(library: TextureLibrary, column: Int, row: Int, tileSize: CGFloat) {
        node = SKSpriteNode(texture: library.texture("lily"), size: library.size("lily"))
        node.anchorPoint = CGPoint(x: 0.5, y: 0.35)
        let x = (CGFloat(column) + 0.5) * tileSize
        top = CGFloat(row) * tileSize + 10
        node.position = CGPoint(x: x, y: top)
        node.zPosition = 13
        span = (x - 20)...(x + 20)
        node.run(.repeatForever(.sequence([.moveBy(x: 0, y: 2, duration: 1.1), .moveBy(x: 0, y: -2, duration: 1.1)])))
    }

    func squash() {
        node.run(.sequence([.scaleY(to: 0.6, duration: 0.06), .scaleY(to: 1.15, duration: 0.1), .scaleY(to: 1, duration: 0.1)]),
                 withKey: "squash")
    }
}
