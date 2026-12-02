import CoreGraphics
import Foundation
import TunkiEngine

/// A level parsed from the ASCII format in `Resources/Levels/*.txt` (legend in the file header).
/// Stands in for LDtk until the level editor pipeline exists.
struct LevelData {
    struct Spawn {
        let kind: Character
        let column: Int
        let row: Int
    }

    var grid: TileGrid
    /// cells[row][column], row 0 at the bottom.
    let cells: [[Character]]
    let spawns: [Spawn]

    static let solidChars: Set<Character> = ["#", "S", "X"]
    static let entityChars: Set<Character> = ["P", "F", "J", "T", "C", "G", "K", "L", "V", "U"]

    init(text: String, tileSize: CGFloat = 16) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.hasPrefix("# ") && !$0.isEmpty }
        let width = lines.map(\.count).max() ?? 0
        let rows = lines.count
        var cells = Array(repeating: Array(repeating: Character("."), count: width), count: rows)
        var spawns: [Spawn] = []
        for (i, line) in lines.enumerated() {
            let row = rows - 1 - i
            for (column, ch) in line.enumerated() {
                cells[row][column] = ch
                if Self.entityChars.contains(ch) { spawns.append(Spawn(kind: ch, column: column, row: row)) }
            }
        }
        var grid = TileGrid(columns: width, rows: rows, tileSize: tileSize)
        for row in 0..<rows {
            for column in 0..<width {
                switch cells[row][column] {
                case "#", "S", "X": grid[column, row] = .solid
                case "=": grid[column, row] = .oneWay
                default: break
                }
            }
        }
        // Shadow-vines block 3 tiles until burned
        for spawn in spawns where spawn.kind == "V" {
            for r in spawn.row..<(spawn.row + 3) { grid[spawn.column, r] = .solid }
        }
        self.grid = grid
        self.cells = cells
        self.spawns = spawns
    }

    func char(_ column: Int, _ row: Int) -> Character {
        guard row >= 0, row < cells.count, column >= 0, column < cells[row].count else { return "." }
        return cells[row][column]
    }

    /// Top surface y of the highest solid tile under `column`, at or below `row`.
    func groundTop(column: Int, below row: Int) -> CGFloat? {
        var r = min(row, grid.rows - 1)
        while r >= 0 {
            if grid[column, r] != .empty { return CGFloat(r + 1) * grid.tileSize }
            r -= 1
        }
        return nil
    }
}
