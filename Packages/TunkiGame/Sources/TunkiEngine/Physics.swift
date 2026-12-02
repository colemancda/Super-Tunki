import CoreGraphics

/// What a tile does to bodies.
public enum TileKind: UInt8, Sendable {
    case empty
    case solid
    /// Blocks only from above (logs, ledges); bodies jump up through it.
    case oneWay
}

/// The collision grid. Column 0 / row 0 is the bottom-left tile, matching SpriteKit's y-up space.
public struct TileGrid: Sendable {
    public let columns: Int
    public let rows: Int
    public let tileSize: CGFloat
    private var cells: [TileKind]

    public init(columns: Int, rows: Int, tileSize: CGFloat = 16) {
        self.columns = columns
        self.rows = rows
        self.tileSize = tileSize
        cells = Array(repeating: .empty, count: columns * rows)
    }

    /// Outside the level, the sides are walls and above/below is open (falling out is a pit).
    public subscript(column: Int, row: Int) -> TileKind {
        get {
            if column < 0 || column >= columns { return .solid }
            if row < 0 || row >= rows { return .empty }
            return cells[row * columns + column]
        }
        set {
            guard column >= 0, column < columns, row >= 0, row < rows else { return }
            cells[row * columns + column] = newValue
        }
    }

    public func column(at x: CGFloat) -> Int { Int((x / tileSize).rounded(.down)) }
    public func row(at y: CGFloat) -> Int { Int((y / tileSize).rounded(.down)) }
    public var pixelSize: CGSize { CGSize(width: CGFloat(columns) * tileSize, height: CGFloat(rows) * tileSize) }
}

/// An axis-aligned box moved by `KinematicPhysics`. `position` is the bottom-centre (the feet).
public struct Body: Sendable {
    public var position: CGPoint
    public var size: CGSize
    public var velocity: CGVector = .zero
    public var onGround = false
    /// -1 when the last step hit a wall on the left, +1 on the right, 0 otherwise.
    public var hitWall = 0
    public var hitCeiling = false
    /// Fall through one-way tiles this step (down + jump).
    public var dropThrough = false

    public init(position: CGPoint, size: CGSize) {
        self.position = position
        self.size = size
    }

    public var frame: CGRect {
        CGRect(x: position.x - size.width / 2, y: position.y, width: size.width, height: size.height)
    }
}

/// Deterministic tile collision for platformer bodies: move on x, resolve, then on y, resolve.
/// Speeds must stay under one tile per step (at 120 Hz that is 1,920 px/s), so no sweeping is needed.
public enum KinematicPhysics {
    private static let epsilon: CGFloat = 0.001

    public static func step(_ body: inout Body, in grid: TileGrid, dt: CGFloat) {
        body.hitWall = 0
        body.hitCeiling = false
        let size = grid.tileSize
        let half = body.size.width / 2

        // Horizontal
        let dx = body.velocity.dx * dt
        if dx != 0 {
            var x = body.position.x + dx
            let bottomRow = grid.row(at: body.position.y + epsilon)
            let topRow = grid.row(at: body.position.y + body.size.height - epsilon)
            if dx > 0 {
                let c = grid.column(at: x + half - epsilon)
                if (bottomRow...topRow).contains(where: { grid[c, $0] == .solid }) {
                    x = CGFloat(c) * size - half
                    body.velocity.dx = 0
                    body.hitWall = 1
                }
            } else {
                let c = grid.column(at: x - half + epsilon)
                if (bottomRow...topRow).contains(where: { grid[c, $0] == .solid }) {
                    x = CGFloat(c + 1) * size + half
                    body.velocity.dx = 0
                    body.hitWall = -1
                }
            }
            body.position.x = x
        }

        // Vertical
        var y = body.position.y + body.velocity.dy * dt
        let left = grid.column(at: body.position.x - half + epsilon)
        let right = grid.column(at: body.position.x + half - epsilon)
        body.onGround = false
        if body.velocity.dy <= 0 {
            let r = grid.row(at: y - epsilon)
            let top = CGFloat(r + 1) * size
            let landed = (left...right).contains { c in
                switch grid[c, r] {
                case .solid: return true
                case .oneWay: return !body.dropThrough && body.position.y >= top - 0.5
                case .empty: return false
                }
            }
            if landed {
                y = top
                body.velocity.dy = 0
                body.onGround = true
            }
        } else {
            let r = grid.row(at: y + body.size.height - epsilon)
            if (left...right).contains(where: { grid[$0, r] == .solid }) {
                y = CGFloat(r) * size - body.size.height
                body.velocity.dy = 0
                body.hitCeiling = true
            }
        }
        body.position.y = y
    }

    /// True when there is floor just past the body's leading edge (for patrolling enemies).
    public static func hasFloorAhead(_ body: Body, in grid: TileGrid, direction: CGFloat) -> Bool {
        let x = body.position.x + direction * (body.size.width / 2 + 2)
        return grid[grid.column(at: x), grid.row(at: body.position.y - 1)] != .empty
    }
}
