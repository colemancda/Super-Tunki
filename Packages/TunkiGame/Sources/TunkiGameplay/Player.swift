import SpriteKit
import TunkiEngine

/// Movement tunables (logical pixels and seconds). Moves to MovementTuning.json once hot reload exists.
enum Tuning {
    static let runSpeed: CGFloat = 118
    static let groundAccel: CGFloat = 1100
    static let groundDecel: CGFloat = 1500
    static let airAccel: CGFloat = 760
    static let gravity: CGFloat = 1000
    static let fallGravityScale: CGFloat = 1.3
    static let apexGravityScale: CGFloat = 0.55   // floatier top of the arc while jump is held
    static let jumpSpeed: CGFloat = 372           // about 4.3 tiles
    static let jumpCut: CGFloat = 0.45            // velocity kept when jump is released early
    static let maxFall: CGFloat = 400
    static let coyoteTime = 0.1
    static let jumpBuffer = 0.12
    static let glideMaxFall: CGFloat = 52
    static let glideGravityScale: CGFloat = 0.35
    static let dashSpeed: CGFloat = 300
    static let dashTime = 0.18
    static let dashCooldown = 0.45
    static let stompBounce: CGFloat = 280
    static let stompBounceHeld: CGFloat = 400
    static let lilyBounce: CGFloat = 520
    static let hurtTime = 0.35
    static let invulnerableTime = 1.4
}

/// Tunki: run, variable jump with coyote time and buffering, Flutter Glide, Crest-Dash.
@MainActor
final class Player {
    let node = SKSpriteNode()
    let animator: SpriteAnimator
    var body: Body
    var facing: CGFloat = 1
    var hearts = 3
    private(set) var gliding = false
    private(set) var dashTime = 0.0
    private(set) var dashDirection: CGFloat = 1
    private var dashCooldown = 0.0
    private var airDashUsed = false
    private var coyote = 0.0
    private var buffer = 0.0
    private var canCutJump = false
    private(set) var hurtTime = 0.0
    private(set) var invulnerable = 0.0
    private(set) var dead = false
    private(set) var deadTime = 0.0

    private let idle, walk, rise, apex, fall, glide, dash, hurt, defeat: AnimationClip

    var isDashing: Bool { dashTime > 0 }
    var isVulnerable: Bool { !dead && invulnerable <= 0 && !isDashing }

    init(library: TextureLibrary, position: CGPoint) {
        body = Body(position: position, size: CGSize(width: 12, height: 22))
        animator = SpriteAnimator(sprite: node)
        idle = library.clip("tunki_idle", fps: 7)
        walk = library.clip("tunki_walk", fps: 13)
        rise = library.clip("tunki_jump", fps: 1, frames: [2])
        apex = library.clip("tunki_jump", fps: 1, frames: [4])
        fall = library.clip("tunki_jump", fps: 1, frames: [5])
        glide = library.clip("tunki_glide", fps: 12)
        dash = library.clip("tunki_dash", fps: 18, frames: [3, 4, 5])
        hurt = library.clip("tunki_hurt", fps: 10, frames: [0, 1, 2, 3])
        defeat = library.clip("tunki_hurt", fps: 6, loops: false, frames: [4, 5, 6, 7])
        node.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.zPosition = 20
        animator.play(idle)
        sync()
    }

    func update(input: InputState, previous: InputState, grid: TileGrid, dt: CGFloat) {
        let t = Double(dt)
        if dead {
            deadTime += t
            body.velocity.dy -= Tuning.gravity * dt
            body.position.y += body.velocity.dy * dt
            animator.play(defeat)
            animator.update(t)
            sync()
            return
        }

        let jumpPressed = input.jump && !previous.jump
        let dashPressed = input.dash && !previous.dash
        dashCooldown -= t
        invulnerable -= t
        hurtTime -= t
        buffer = jumpPressed ? Tuning.jumpBuffer : buffer - t
        if body.onGround { coyote = Tuning.coyoteTime; airDashUsed = false } else { coyote -= t }

        let controllable = hurtTime <= 0
        let direction = controllable ? CGFloat(input.horizontal) : 0
        if direction != 0, !isDashing { facing = direction }

        // Horizontal speed
        if isDashing {
            dashTime -= t
            body.velocity.dx = dashDirection * Tuning.dashSpeed
        } else if controllable {
            let target = direction * Tuning.runSpeed
            let accel = body.onGround ? (direction == 0 ? Tuning.groundDecel : Tuning.groundAccel) : Tuning.airAccel
            body.velocity.dx = approach(body.velocity.dx, target, accel * dt)
        }

        // Jump (buffered, with coyote time) and variable height
        if controllable, buffer > 0, coyote > 0, !isDashing {
            body.velocity.dy = Tuning.jumpSpeed
            buffer = 0
            coyote = 0
            canCutJump = true
        }
        if canCutJump, !input.jump, body.velocity.dy > 0 {
            body.velocity.dy *= Tuning.jumpCut
            canCutJump = false
        }
        if body.velocity.dy <= 0 { canCutJump = false }

        // Crest-Dash: once on the ground, once per airtime
        if controllable, dashPressed, dashCooldown <= 0, body.onGround || !airDashUsed {
            dashTime = Tuning.dashTime
            dashCooldown = Tuning.dashCooldown
            dashDirection = facing
            airDashUsed = !body.onGround
            body.velocity.dy = 0
        }

        // Gravity, apex float and Flutter Glide
        gliding = false
        if isDashing {
            body.velocity.dy = 0
        } else {
            var g = Tuning.gravity
            if body.velocity.dy < 0 { g *= Tuning.fallGravityScale }
            if input.jump, abs(body.velocity.dy) < 60 { g *= Tuning.apexGravityScale }
            gliding = controllable && input.jump && !body.onGround && body.velocity.dy < 0
            if gliding {
                body.velocity.dy = max(body.velocity.dy - g * Tuning.glideGravityScale * dt, -Tuning.glideMaxFall)
            } else {
                body.velocity.dy = max(body.velocity.dy - g * dt, -Tuning.maxFall)
            }
        }

        body.dropThrough = input.down && input.jump
        KinematicPhysics.step(&body, in: grid, dt: dt)
        if isDashing, body.hitWall != 0 { dashTime = 0 }

        animate(t)
        sync()
    }

    /// Hit by an enemy from the side: knockback and a short loss of control.
    func takeHit(from x: CGFloat) {
        guard isVulnerable else { return }
        hearts -= 1
        hurtTime = Tuning.hurtTime
        invulnerable = Tuning.invulnerableTime
        let away: CGFloat = body.position.x < x ? -1 : 1
        body.velocity = CGVector(dx: away * 140, dy: 210)
        dashTime = 0
    }

    func bounce(_ speed: CGFloat) {
        body.velocity.dy = speed
        airDashUsed = false
        canCutJump = false
    }

    func die() {
        guard !dead else { return }
        dead = true
        deadTime = 0
        body.velocity = CGVector(dx: 0, dy: 330)
        node.zPosition = 60
    }

    func respawn(at position: CGPoint, invulnerableFor seconds: Double = 1.0) {
        dead = false
        hearts = 3
        body.position = position
        body.velocity = .zero
        invulnerable = seconds
        hurtTime = 0
        dashTime = 0
        node.zPosition = 20
        node.zRotation = 0
    }

    private func animate(_ t: Double) {
        if hurtTime > 0 {
            animator.play(hurt)
        } else if isDashing {
            animator.play(dash)
        } else if !body.onGround {
            if gliding { animator.play(glide) }
            else if body.velocity.dy > 70 { animator.play(rise) }
            else if body.velocity.dy > -70 { animator.play(apex) }
            else { animator.play(fall) }
        } else if abs(body.velocity.dx) > 12 {
            animator.play(walk)
        } else {
            animator.play(idle)
        }
        animator.update(t)
    }

    private func sync() {
        node.position = CGPoint(x: (body.position.x * 4).rounded() / 4, y: (body.position.y * 4).rounded() / 4 - 1)
        node.xScale = facing
        // Blink while invulnerable
        node.alpha = (!dead && invulnerable > 0 && Int(invulnerable * 16) % 2 == 0) ? 0.35 : 1
    }

    private func approach(_ value: CGFloat, _ target: CGFloat, _ step: CGFloat) -> CGFloat {
        value < target ? min(value + step, target) : max(value - step, target)
    }
}
