import CoreGraphics
import Testing
@testable import TunkiEngine

private func floorGrid(oneWayRow: Int? = nil) -> TileGrid {
    var grid = TileGrid(columns: 20, rows: 10)
    for c in 0..<20 { grid[c, 0] = .solid }          // floor top at y = 16
    if let r = oneWayRow { for c in 5..<10 { grid[c, r] = .oneWay } }
    return grid
}

private func simulate(_ body: inout Body, _ grid: TileGrid, steps: Int, gravity: CGFloat = 1000) {
    for _ in 0..<steps {
        body.velocity.dy -= gravity / 120
        KinematicPhysics.step(&body, in: grid, dt: 1 / 120)
    }
}

@Test func fallingBodyLandsOnFloor() {
    var body = Body(position: CGPoint(x: 40, y: 60), size: CGSize(width: 12, height: 22))
    simulate(&body, floorGrid(), steps: 120)
    #expect(body.onGround)
    #expect(body.position.y == 16)
    #expect(body.velocity.dy == 0)
}

@Test func wallStopsHorizontalMotion() {
    var grid = floorGrid()
    for r in 1..<4 { grid[10, r] = .solid }       // wall's left face at x = 160
    var body = Body(position: CGPoint(x: 120, y: 16), size: CGSize(width: 12, height: 22))
    for _ in 0..<120 {
        body.velocity.dx = 100
        body.velocity.dy -= 1000 / 120
        KinematicPhysics.step(&body, in: grid, dt: 1 / 120)
    }
    #expect(body.position.x == 154)
    #expect(body.hitWall == 1)
}

@Test func oneWayLetsBodiesJumpUpAndLandsThemOnTop() {
    let grid = floorGrid(oneWayRow: 3)            // one-way top at y = 64
    var body = Body(position: CGPoint(x: 112, y: 16), size: CGSize(width: 12, height: 22))
    body.velocity.dy = 380                         // apex about 72 px above the floor
    simulate(&body, grid, steps: 150)
    #expect(body.onGround)
    #expect(body.position.y == 64)
}

@Test func dropThroughFallsPastOneWay() {
    let grid = floorGrid(oneWayRow: 3)
    var body = Body(position: CGPoint(x: 112, y: 64), size: CGSize(width: 12, height: 22))
    body.dropThrough = true
    simulate(&body, grid, steps: 90)
    #expect(body.position.y == 16)
}

@Test func headHitsCeiling() {
    var grid = floorGrid()
    for c in 0..<20 { grid[c, 4] = .solid }       // ceiling bottom at y = 64
    var body = Body(position: CGPoint(x: 40, y: 16), size: CGSize(width: 12, height: 22))
    body.velocity.dy = 400
    KinematicPhysics.step(&body, in: grid, dt: 1 / 120)
    for _ in 0..<20 { body.velocity.dy = max(body.velocity.dy, 300); KinematicPhysics.step(&body, in: grid, dt: 1 / 120) }
    #expect(body.position.y + body.size.height <= 64)
}

@Test func patrolSeesLedge() {
    var grid = TileGrid(columns: 10, rows: 5)
    for c in 0..<5 { grid[c, 0] = .solid }
    let body = Body(position: CGPoint(x: 72, y: 16), size: CGSize(width: 12, height: 10))
    #expect(!KinematicPhysics.hasFloorAhead(body, in: grid, direction: 1))
    #expect(KinematicPhysics.hasFloorAhead(body, in: grid, direction: -1))
}

@Test func inputScriptParses() {
    let input = InputState(script: "right+jump")
    #expect(input.right && input.jump && !input.left && !input.dash)
    #expect(input.horizontal == 1)
}
