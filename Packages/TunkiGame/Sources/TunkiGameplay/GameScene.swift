import SpriteKit
import TunkiEngine

/// The World 1 test level: Selva Alta parallax, ground and temple tiles, frogs, jaguar cubs,
/// toucans, coins, Golden Tumi, lily pads, cracked blocks and shadow-vines, and a Sun Disc fragment as the goal.
/// HUD: portrait and lives, hearts, coins, the Solar Meter, Golden Tumi and Sun Disc slots. Esc / P / Menu pauses.
@MainActor
public final class GameScene: SKScene {
    public static let logicalSize = CGSize(width: 480, height: 270)
    static let step: CGFloat = 1.0 / 120.0
    /// Solar Meter: each Inti coin adds `sunPerCoin`; burning shadow-vines costs `sunPerBurn`.
    static let sunPerCoin = 5
    static let sunPerBurn = 25
    static let sunMax = 100

    private let library = Assets.library
    private var level: LevelData
    private let world = SKNode()
    private let cameraNode = SKCameraNode()
    private var rig: CameraRig
    private let player: Player
    private var enemies: [Enemy] = []
    private var coins: [Coin] = []
    private var tumis: [(node: SKSpriteNode, center: CGPoint, index: Int, taken: Bool)] = []
    private var breakables: [Breakable] = []
    private var lilies: [LilyPad] = []
    private var checkpoints: [CGPoint] = []
    private var foreground: [SKSpriteNode] = []
    private var frontNodes: [SKSpriteNode] = []
    private var layers: [ParallaxLayer] = []
    private let goal = SKSpriteNode()
    private var goalPosition = CGPoint.zero
    private let startPosition: CGPoint
    private var respawnPosition: CGPoint

    // HUD
    private let hud = SKNode()
    private var heartNodes: [SKSpriteNode] = []
    private let livesLabel = UIText.label("x3", size: 9, align: .left)
    private let coinLabel = UIText.label("00", size: 9, align: .left)
    private let meter = SKNode()
    private var meterSegments: [SKSpriteNode] = []
    private var tumiSlots: [SKSpriteNode] = []
    private var discSlots: [SKSpriteNode] = []
    private let banner = UIText.label("", size: 15, color: UIText.gold)
    private let subBanner = UIText.label("", size: 8)
    private let hint = UIText.label("", size: 8)

    // Pause
    private let pauseLayer = SKNode()
    private var pauseMenu: MenuList!

    // State
    private var coinCount = 0
    private var lives = 3
    private var sun = 0
    private var cleared = false
    private var clearedTime = 0.0
    private(set) public var isGamePaused = false
    private var hintCooldown = 0.0
    private var accumulator: CGFloat = 0
    private var lastTime: TimeInterval?
    private var input = InputState()
    private var previousInput = InputState()
    private let keyboard = Keyboard()
    private var edges = Edges()
    private var time: Double = 0

    /// When true, `update(_:)` does nothing and the owner drives time with `simulate(frames:input:)`.
    public var manualStepping = false

    public init(levelName: String = "w1_test") throws {
        let text = try String(contentsOf: Assets.resources.appendingPathComponent("Levels/\(levelName).txt"), encoding: .utf8)
        level = LevelData(text: text)
        let tile = level.grid.tileSize
        let start = level.spawns.first { $0.kind == "P" }.map { CGPoint(x: (CGFloat($0.column) + 0.5) * tile, y: CGFloat($0.row) * tile) }
            ?? CGPoint(x: 40, y: 64)
        startPosition = start
        respawnPosition = start
        player = Player(library: Assets.library, position: start)
        rig = CameraRig(position: start, viewSize: Self.logicalSize,
                        bounds: CGRect(origin: .zero, size: level.grid.pixelSize))
        super.init(size: Self.logicalSize)
        scaleMode = .aspectFit
        backgroundColor = SKColor(red: 0.55, green: 0.78, blue: 0.74, alpha: 1)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)

        addChild(world)
        addChild(cameraNode)
        camera = cameraNode
        buildParallax()
        buildTiles()
        buildEntities()
        world.addChild(player.node)
        buildHUD()
        buildPauseMenu()
        rig.snap(to: start, facing: 1)
        updateCameraAndLayers(dt: 0)
        showBanner("WORLD 1-T", sub: "SELVA ALTA", hold: 2.2)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: - Building the level

    private func buildParallax() {
        let screen = Self.logicalSize
        // Sky and far ridges: fixed to the screen
        let sky = ParallaxLayer(factor: CGVector(dx: 0, dy: 0))
        sky.zPosition = -100
        let skySprite = SKSpriteNode(texture: library.texture("bg_sky"), size: screen)
        sky.addChild(skySprite)
        // Far canopy: slow, wraps
        let canopy = ParallaxLayer(factor: CGVector(dx: 0.22, dy: 1), wrapWidth: screen.width)
        canopy.zPosition = -80
        for k in -1...1 {
            let s = SKSpriteNode(texture: library.texture("bg_canopy"), size: screen)
            s.anchorPoint = .zero
            s.position = CGPoint(x: CGFloat(k) * screen.width, y: -6)
            canopy.addChild(s)
        }
        // Mid trees and lianas: placed along the level at half speed, tinted toward the haze
        let mid = ParallaxLayer(factor: CGVector(dx: 0.5, dy: 1))
        mid.zPosition = -60
        var x: CGFloat = -60
        var i = 0
        let span = level.grid.pixelSize.width * 0.5 + screen.width
        let order = [0, 2, 1, 3, 0, 1, 2, 3]
        while x < span {
            let frame = order[i % order.count]
            let tree = SKSpriteNode(texture: library.texture("bg_tree", frame: frame), size: library.size("bg_tree"))
            tree.anchorPoint = CGPoint(x: 0.5, y: 0)
            tree.position = CGPoint(x: x, y: frame >= 2 ? 34 : 18)
            tree.setScale(frame == 0 ? 1.0 : 0.85)
            tree.color = SKColor(red: 0.50, green: 0.72, blue: 0.70, alpha: 1)
            tree.colorBlendFactor = 0.55
            tree.alpha = 0.92
            mid.addChild(tree)
            if i % 4 == 1 {
                let liana = SKSpriteNode(texture: library.texture("bg_liana"), size: library.size("bg_liana"))
                liana.anchorPoint = CGPoint(x: 0.5, y: 1)
                liana.position = CGPoint(x: x + 70, y: level.grid.pixelSize.height + 6)
                liana.color = tree.color
                liana.colorBlendFactor = 0.55
                liana.alpha = 0.92
                mid.addChild(liana)
            }
            x += CGFloat([118, 150, 96, 170][i % 4])
            i += 1
        }
        layers = [sky, canopy, mid]
        layers.forEach { world.addChild($0) }
    }

    private func buildTiles() {
        let tile = level.grid.tileSize
        func group(_ name: String) -> [SKTileGroup] {
            library.frames(name).map { SKTileGroup(tileDefinition: SKTileDefinition(texture: $0, size: CGSize(width: tile, height: tile))) }
        }
        // Ground: the first three rows under a surface come from one seamless ledge strip (24 tiles wide),
        // deeper rows from one seamless 8x8 earth fill, so no tile repeats in a short checkerboard.
        // Ruins: 2x2-tile carved blocks (4 designs) laid on an even grid.
        let top = group("ground_top"), fill = group("ground_fill"), ruin = group("ruin_block")
        let map = SKTileMapNode(tileSet: SKTileSet(tileGroups: top + fill + ruin), columns: level.grid.columns,
                                rows: level.grid.rows, tileSize: CGSize(width: tile, height: tile))
        map.anchorPoint = .zero
        map.zPosition = 0
        let solid: Set<Character> = ["#", "S", "X"]
        func isSolid(_ c: Int, _ r: Int) -> Bool { solid.contains(level.char(c, r)) }
        func hash(_ c: Int, _ r: Int) -> Int { ((c &* 73856093) ^ (r &* 19349663)) & 0x7FFF }
        @discardableResult func sprite(_ name: String, _ frame: Int = 0, anchor: CGPoint, at p: CGPoint, z: CGFloat) -> SKSpriteNode {
            let node = SKSpriteNode(texture: library.texture(name, frame: frame), size: library.size(name))
            node.anchorPoint = anchor
            node.position = p
            node.zPosition = z
            world.addChild(node)
            return node
        }
        var decorations: [(CGPoint, Int)] = []
        for row in 0..<level.grid.rows {
            for column in 0..<level.grid.columns {
                let ch = level.char(column, row)
                let surfaceY = CGFloat(row + 1) * tile
                switch ch {
                case "#":
                    var depth = 0
                    while level.char(column, row + depth + 1) == "#" { depth += 1 }
                    let covered = isSolid(column, row + 1)
                    // Ground under a stone block or cracked block keeps the ledge's earth band, one row down
                    if covered, level.char(column, row + 1) != "#" { depth = min(depth + 1, 2) }
                    if depth < 3 {
                        map.setTileGroup(top[depth * 24 + column % 24], forColumn: column, row: row)
                    } else {
                        // Fill starts right under the ledge band so its top edge always meets the strip's bottom
                        map.setTileGroup(fill[((depth - 3) % 8) * 8 + column % 8], forColumn: column, row: row)
                    }
                    guard !covered else { break }
                    // Rounded mossy ends where the ledge meets open air, cropped to the ground's thickness
                    var thickness = 1
                    while level.char(column, row - thickness) == "#" { thickness += 1 }
                    for side in [-1, 1] where !isSolid(column + side, row) {
                        let cap = SKSpriteNode(texture: library.texture("ground_cap", frame: side < 0 ? 0 : 1),
                                               size: library.size("ground_cap"))
                        cap.anchorPoint = CGPoint(x: side < 0 ? 0 : 1, y: 1)
                        let x = side < 0 ? CGFloat(column) * tile - 3 : CGFloat(column + 1) * tile + 3
                        let crop = SKCropNode()
                        let visible = CGFloat(thickness) * tile + 6
                        let mask = SKSpriteNode(color: .white, size: CGSize(width: cap.size.width + 2, height: visible))
                        mask.anchorPoint = cap.anchorPoint
                        mask.position = CGPoint(x: side < 0 ? -1 : 1, y: 1)
                        crop.maskNode = mask
                        crop.addChild(cap)
                        crop.position = CGPoint(x: x, y: surfaceY + 1)
                        crop.zPosition = 1
                        world.addChild(crop)
                    }
                    let h = hash(column, row)
                    if !LevelData.entityChars.contains(level.char(column, row + 1)) {
                        if h % 5 == 0 {
                            decorations.append((CGPoint(x: (CGFloat(column) + 0.5) * tile, y: surfaceY - 3), h))
                        } else if h % 11 == 3 {
                            let rock = sprite("boulder", anchor: CGPoint(x: 0.5, y: 0), at: CGPoint(x: (CGFloat(column) + 0.5) * tile, y: surfaceY - 4), z: 4)
                            rock.setScale(0.7 + CGFloat(h % 3) * 0.15)
                        }
                    }
                case "S":
                    let variant = hash(column / 2, row / 2) % 4
                    let part = column % 2 + (row % 2 == 1 ? 0 : 2)
                    map.setTileGroup(ruin[variant * 4 + part], forColumn: column, row: row)
                    guard !isSolid(column, row + 1) else { break }
                    // Carved lintel with moss on every exposed top, moss rolling over open ends
                    sprite("ruin_top", column % 4, anchor: CGPoint(x: 0, y: 1), at: CGPoint(x: CGFloat(column) * tile, y: surfaceY + 3), z: 3)
                    if !isSolid(column - 1, row) {
                        sprite("ruin_cap", 0, anchor: CGPoint(x: 0, y: 1), at: CGPoint(x: CGFloat(column) * tile - 4, y: surfaceY + 3), z: 4)
                        if hash(column, row) % 2 == 0, level.char(column, row - 1) == "S" {
                            sprite("moss_drape", anchor: CGPoint(x: 0.5, y: 1), at: CGPoint(x: CGFloat(column) * tile + 2, y: surfaceY - 2), z: 4)
                        }
                    }
                    if !isSolid(column + 1, row) {
                        sprite("ruin_cap", 1, anchor: CGPoint(x: 1, y: 1), at: CGPoint(x: CGFloat(column + 1) * tile + 4, y: surfaceY + 3), z: 4)
                    }
                default: break
                }
            }
        }
        world.addChild(map)

        // Mossy logs over each run of one-way tiles, roots or moss hanging underneath
        for row in 0..<level.grid.rows {
            var column = 0
            while column < level.grid.columns {
                guard level.char(column, row) == "=" else { column += 1; continue }
                var end = column
                while level.char(end + 1, row) == "=" { end += 1 }
                let width = CGFloat(end - column + 1) * tile + 10
                let native = library.size("log_mossy")
                let log = sprite("log_mossy", anchor: CGPoint(x: 0, y: 1),
                                 at: CGPoint(x: CGFloat(column) * tile - 5, y: CGFloat(row + 1) * tile + 4), z: 2)
                log.size = CGSize(width: width, height: min(native.height * width / native.width, 24))
                let hang = hash(column, row) % 2 == 0 ? "hang_roots" : "hang_moss"
                sprite(hang, anchor: CGPoint(x: 0.5, y: 1),
                       at: CGPoint(x: CGFloat(column) * tile + width * 0.6, y: CGFloat(row + 1) * tile - 10), z: 1)
                column = end + 1
            }
        }

        // Ferns on the grass (behind Tunki) and big plants in front (fade when Tunki is behind them)
        for (i, deco) in decorations.enumerated() {
            let fern = SKSpriteNode(texture: library.texture("deco_ferns", frame: deco.1 % 3), size: library.size("deco_ferns"))
            fern.anchorPoint = CGPoint(x: 0.5, y: 0)
            fern.position = deco.0
            fern.zPosition = 5
            fern.xScale = deco.1 % 2 == 0 ? 1 : -1
            world.addChild(fern)
            if i % 3 == 1 {
                let plant = SKSpriteNode(texture: library.texture("fg_plant", frame: deco.1 % 8), size: library.size("fg_plant"))
                plant.anchorPoint = CGPoint(x: 0.5, y: 0)
                plant.position = CGPoint(x: deco.0.x + 6, y: deco.0.y - 10)
                plant.zPosition = 40
                plant.setScale(0.8)
                world.addChild(plant)
                foreground.append(plant)
            }
        }
        buildFrontLayer()
    }

    /// Dark leaves and branches between the camera and the action, moving faster than the level
    /// (like the framing foliage in the concept art). They fade while Tunki is behind them.
    private func buildFrontLayer() {
        let front = ParallaxLayer(factor: CGVector(dx: 1.35, dy: 1))
        front.zPosition = 50
        let span = level.grid.pixelSize.width * 1.35 + Self.logicalSize.width
        var x: CGFloat = 220
        var i = 0
        while x < span {
            let bush = SKSpriteNode(texture: library.texture("fg_bush", frame: i % 3), size: library.size("fg_bush"))
            bush.anchorPoint = CGPoint(x: 0.5, y: 0)
            bush.position = CGPoint(x: x, y: -58 + CGFloat(i % 2) * 6)
            bush.xScale = i % 2 == 0 ? 1 : -1
            front.addChild(bush)
            frontNodes.append(bush)
            if i % 2 == 0 {
                let node = SKSpriteNode(texture: library.texture("fg_lianas"), size: library.size("fg_lianas"))
                node.anchorPoint = CGPoint(x: 0.5, y: 1)
                node.position = CGPoint(x: x + 260, y: level.grid.pixelSize.height + 8)
                node.xScale = i % 8 == 4 ? -1 : 1
                front.addChild(node)
                frontNodes.append(node)
            }
            x += CGFloat([430, 520, 380, 610][i % 4])
            i += 1
        }
        layers.append(front)
        world.addChild(front)
    }

    private func buildEntities() {
        let tile = level.grid.tileSize
        for spawn in level.spawns {
            let feet = CGPoint(x: (CGFloat(spawn.column) + 0.5) * tile, y: CGFloat(spawn.row) * tile)
            switch spawn.kind {
            case "F": add(Frog(library: library, position: feet))
            case "J": add(Jaguar(library: library, position: feet))
            case "T": add(Toucan(library: library, position: feet))
            case "C":
                let coin = Coin(library: library, center: CGPoint(x: feet.x, y: feet.y + tile / 2),
                                phase: Double(spawn.column) * 0.07)
                coins.append(coin)
                world.addChild(coin.node)
            case "L":
                let lily = LilyPad(library: library, column: spawn.column, row: spawn.row, tileSize: tile)
                lilies.append(lily)
                world.addChild(lily.node)
            case "V":
                let vines = Breakable(kind: .shadowVines, library: library, column: spawn.column, row: spawn.row, tileSize: tile)
                breakables.append(vines)
                world.addChild(vines.node)
            case "U":
                let center = CGPoint(x: feet.x, y: feet.y + tile * 0.7)
                let tumi = SKSpriteNode(texture: library.texture("hud_tumi"), size: library.size("hud_tumi"))
                tumi.setScale(1.5)
                tumi.position = center
                tumi.zPosition = 12
                tumi.run(.repeatForever(.sequence([.moveBy(x: 0, y: 3, duration: 0.8), .moveBy(x: 0, y: -3, duration: 0.8)])))
                tumi.run(.repeatForever(.sequence([.colorize(with: .white, colorBlendFactor: 0.45, duration: 0.5),
                                                   .colorize(withColorBlendFactor: 0, duration: 0.5), .wait(forDuration: 0.6)])))
                world.addChild(tumi)
                tumis.append((tumi, center, tumis.count, false))
            case "K": checkpoints.append(feet)
            case "G":
                goalPosition = CGPoint(x: feet.x, y: feet.y + tile / 2)
                goal.texture = library.texture("sun_disc")
                goal.size = library.size("sun_disc")
                goal.position = goalPosition
                goal.zPosition = 12
                goal.run(.repeatForever(.sequence([.moveBy(x: 0, y: 4, duration: 0.9), .moveBy(x: 0, y: -4, duration: 0.9)])))
                goal.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 8)))
                world.addChild(goal)
            default: break
            }
        }
        for row in 0..<level.grid.rows {
            for column in 0..<level.grid.columns where level.char(column, row) == "X" {
                let block = Breakable(kind: .crackedBlock, library: library, column: column, row: row, tileSize: tile)
                breakables.append(block)
                world.addChild(block.node)
            }
        }
    }

    private func add(_ enemy: Enemy) {
        enemies.append(enemy)
        world.addChild(enemy.node)
    }


    // MARK: - HUD

    private func buildHUD() {
        cameraNode.addChild(hud)
        hud.zPosition = 100
        let half = CGSize(width: Self.logicalSize.width / 2, height: Self.logicalSize.height / 2)
        let row1 = half.height - 14, row2 = half.height - 34
        func sprite(_ name: String, at point: CGPoint) -> SKSpriteNode {
            let node = SKSpriteNode(texture: library.texture(name), size: library.size(name))
            node.position = point
            hud.addChild(node)
            return node
        }

        // Portrait, lives, hearts, coins
        _ = sprite("hud_portrait", at: CGPoint(x: -half.width + 16, y: row1))
        livesLabel.position = CGPoint(x: -half.width + 27, y: row1 - 4)
        hud.addChild(livesLabel)
        for i in 0..<3 {
            heartNodes.append(sprite("hud_heart_full", at: CGPoint(x: -half.width + 54 + CGFloat(i) * 13, y: row1)))
        }
        _ = sprite("hud_coin", at: CGPoint(x: -half.width + 101, y: row1))
        coinLabel.position = CGPoint(x: -half.width + 109, y: row1)
        hud.addChild(coinLabel)

        // Solar Meter: 4 segments of 25 sun each
        let frame = SKSpriteNode(texture: library.texture("hud_meter"), size: library.size("hud_meter"))
        meter.position = CGPoint(x: -half.width + 51, y: row2)
        meter.addChild(frame)
        for x in [-16.6, -0.8, 14.9, 30.7] {
            let seg = SKSpriteNode(texture: library.texture("hud_meter_seg"), size: library.size("hud_meter_seg"))
            seg.position = CGPoint(x: x, y: 0)
            seg.zPosition = 1
            meter.addChild(seg)
            meterSegments.append(seg)
        }
        hud.addChild(meter)

        // Sun Disc fragments (top right) and Golden Tumi (under them)
        for i in 0..<4 {
            discSlots.append(sprite("hud_disc", at: CGPoint(x: half.width - 53 + CGFloat(i) * 13, y: row1)))
        }
        for i in 0..<3 {
            tumiSlots.append(sprite("hud_tumi", at: CGPoint(x: half.width - 33 + CGFloat(i) * 10, y: row2 + 1)))
        }

        for label in [banner, subBanner] { hud.addChild(label) }
        banner.position = CGPoint(x: 0, y: 34)
        subBanner.position = CGPoint(x: 0, y: 16)
        banner.alpha = 0
        subBanner.alpha = 0
        hint.position = CGPoint(x: 0, y: -half.height + 14)
        hint.alpha = 0
        hud.addChild(hint)
        refreshHUD()
    }

    private func refreshHUD() {
        for (i, heart) in heartNodes.enumerated() {
            heart.texture = library.texture(i < player.hearts ? "hud_heart_full" : "hud_heart_empty")
        }
        UIText.set(livesLabel, "x\(max(lives, 0))")
        UIText.set(coinLabel, String(format: "%02d", coinCount))
        for (k, seg) in meterSegments.enumerated() {
            let fill = CGFloat(sun - k * Self.sunPerBurn) / CGFloat(Self.sunPerBurn)
            seg.alpha = fill >= 1 ? 1 : max(0, fill) * 0.45
        }
        let ready = sun >= Self.sunPerBurn
        if ready != (meter.action(forKey: "ready") != nil) {
            if ready {
                meter.run(.repeatForever(.sequence([.scale(to: 1.06, duration: 0.4), .scale(to: 1, duration: 0.4)])), withKey: "ready")
            } else {
                meter.removeAction(forKey: "ready")
                meter.setScale(1)
            }
        }
        for (i, slot) in tumiSlots.enumerated() { setFound(slot, i < tumis.count && tumis[i].taken) }
        for (i, slot) in discSlots.enumerated() { setFound(slot, i == 0 && cleared) }
    }

    /// Collectible slots: the gold sprite when found, a dim stone-blue ghost of it while missing.
    private func setFound(_ slot: SKSpriteNode, _ found: Bool) {
        slot.color = SKColor(red: 0.16, green: 0.2, blue: 0.24, alpha: 1)
        slot.colorBlendFactor = found ? 0 : 0.85
        slot.alpha = found ? 1 : 0.7
    }

    private func showBanner(_ title: String, sub: String = "", hold: Double = 2.5) {
        UIText.set(banner, title)
        UIText.set(subBanner, sub)
        for (label, delay) in [(banner, 0.0), (subBanner, 0.15)] {
            label.removeAllActions()
            label.alpha = 0
            label.setScale(0.6)
            var steps: [SKAction] = [.wait(forDuration: delay),
                                     .group([.fadeIn(withDuration: 0.25), .scale(to: 1, duration: 0.25)])]
            if hold > 0 { steps += [.wait(forDuration: hold), .fadeOut(withDuration: 0.5)] }
            label.run(.sequence(steps))
        }
    }

    private func showHint(_ text: String) {
        guard hintCooldown <= 0 else { return }
        hintCooldown = 3
        UIText.set(hint, text)
        hint.removeAllActions()
        hint.alpha = 1
        hint.run(.sequence([.wait(forDuration: 2.2), .fadeOut(withDuration: 0.5)]))
    }

    // MARK: - Pause

    private func buildPauseMenu() {
        let dim = SKSpriteNode(color: SKColor(red: 0.03, green: 0.02, blue: 0.06, alpha: 0.6), size: Self.logicalSize)
        pauseLayer.addChild(dim)
        pauseLayer.addChild(makePanel(library, size: CGSize(width: 176, height: 150)))
        let title = UIText.label("PAUSED", size: 13, color: UIText.gold)
        title.position = CGPoint(x: 0, y: 48)
        pauseLayer.addChild(title)
        pauseMenu = MenuList(library: library, items: [
            .init(title: "RESUME") { [unowned self] in setPaused(false) },
            .init(title: "RESTART") { [unowned self] in restart() },
            .init(title: "TITLE") { [unowned self] in goToTitle() },
        ], spacing: 26, width: 100)
        pauseMenu.position = CGPoint(x: 6, y: 18)
        pauseLayer.addChild(pauseMenu)
        pauseLayer.zPosition = 200
        pauseLayer.isHidden = true
        cameraNode.addChild(pauseLayer)
    }

    /// Opens or closes the pause menu (also used by headless screenshots).
    public func setPaused(_ paused: Bool) {
        guard paused != isGamePaused, !cleared || !paused else { return }
        isGamePaused = paused
        pauseLayer.isHidden = !paused
        world.isPaused = paused
        if paused {
            pauseLayer.alpha = 0
            pauseLayer.run(.fadeIn(withDuration: 0.12))
        }
    }

    // MARK: - Loop

    public override func update(_ currentTime: TimeInterval) {
        guard !manualStepping else { return }
        let dt = CGFloat(min(currentTime - (lastTime ?? currentTime), 0.1))
        lastTime = currentTime
        accumulator += dt
        var steps = 0
        while accumulator >= Self.step, steps < 8 {
            input = keyboard.state | GamepadInput.read()
            fixedStep()
            accumulator -= Self.step
            steps += 1
        }
    }

    /// Advances the game `frames` fixed steps with a scripted input (headless screenshots, tests).
    public func simulate(frames: Int, input scripted: InputState) {
        for _ in 0..<frames {
            input = scripted
            fixedStep()
        }
    }

    /// Moves Tunki to the ground at a column (headless screenshots).
    public func warp(toColumn column: Int) {
        let tile = level.grid.tileSize
        let top = level.groundTop(column: column, below: level.grid.rows - 1) ?? CGFloat(level.grid.rows) * tile
        player.respawn(at: CGPoint(x: (CGFloat(column) + 0.5) * tile, y: top), invulnerableFor: 0)
        rig.snap(to: player.body.position, facing: 1)
        updateCameraAndLayers(dt: 0)
    }

    /// Debug and screenshot helper: sets the coin count and Solar Meter directly.
    public func grant(coins: Int, sun: Int) {
        coinCount = coins
        self.sun = min(sun, Self.sunMax)
        refreshHUD()
    }

    // MARK: - Autoplay (headless level check)

    private var botJumpHeld = false
    public var isCleared: Bool { cleared }
    public var playerColumn: Int { level.grid.column(at: player.body.position.x) }
    public var debugLine: String {
        let b = player.body
        return String(format: "x %.0f (col %d) y %.0f vy %.0f ground %d hearts %d lives %d dead %d sun %d",
                      b.position.x, playerColumn, b.position.y, b.velocity.dy, b.onGround ? 1 : 0, player.hearts, lives, player.dead ? 1 : 0, sun)
    }

    /// A simple bot for checking that a level can be finished: runs right, jumps walls and gaps,
    /// glides over pits and dashes into shadow-vines once the Solar Meter allows it.
    public func autopilot() -> InputState {
        let grid = level.grid, tile = grid.tileSize, b = player.body
        var out = InputState(right: true)
        let aheadX = b.position.x + b.size.width / 2 + tile * 0.6
        let c = grid.column(at: aheadX), r = grid.row(at: b.position.y + 2)
        let wall = (0...3).contains { grid[c, r + $0] != .empty }
        let goalNear = abs(goalPosition.x - b.position.x) < tile * 2
        let gap = !KinematicPhysics.hasFloorAhead(b, in: grid, direction: 1) || goalNear
        let vines = breakables.contains { !$0.broken && $0.kind == .shadowVines
            && $0.rect.minX - (b.position.x + b.size.width / 2) < tile * 1.2 && $0.rect.maxX > b.position.x }
        if vines, sun >= Self.sunPerBurn { out.dash = Int(time * 10) % 2 == 0; out.right = true; return out }
        if b.onGround {
            if (wall || gap) && !botJumpHeld { botJumpHeld = true } else if botJumpHeld && !(wall || gap) { botJumpHeld = false }
            if b.onGround && previousInput.jump { botJumpHeld = false }
        } else {
            let lilyAhead = lilies.contains { $0.span.upperBound > b.position.x && $0.span.lowerBound < b.position.x + tile * 2 }
            botJumpHeld = b.velocity.dy > 0 || (!lilyAhead && level.groundTop(column: grid.column(at: b.position.x), below: grid.row(at: b.position.y)) == nil)
        }
        out.jump = botJumpHeld
        return out
    }

    private func fixedStep() {
        let dt = Self.step
        let pressed = edges.next(input)
        defer { previousInput = input }

        if isGamePaused {
            if pressed.back { setPaused(false) } else { pauseMenu.handle(pressed, dt: Double(dt)) }
            return
        }
        if pressed.back, !cleared, !player.dead {
            setPaused(true)
            return
        }

        time += Double(dt)
        hintCooldown -= Double(dt)
        if cleared {
            clearedTime += Double(dt)
            player.update(input: InputState(), previous: InputState(), grid: level.grid, dt: dt)
            updateCameraAndLayers(dt: dt)
            if clearedTime > 1.2, pressed.confirm || pressed.jump { goToTitle() }
            return
        }

        if player.isDashing { breakAhead() }
        let feetBefore = player.body.position.y
        player.update(input: input, previous: previousInput, grid: level.grid, dt: dt)
        landOnLilies(feetBefore: feetBefore)

        for enemy in enemies { enemy.update(dt: dt, grid: level.grid, player: player) }
        enemies.removeAll { enemy in
            if enemy.removed { enemy.node.removeFromParent() }
            return enemy.removed
        }
        resolveEnemyContacts()
        collectCoins()
        collectTumis()

        // Checkpoints and falling out of the level
        for point in checkpoints where player.body.position.x > point.x && point.x > respawnPosition.x {
            respawnPosition = point
        }
        if !player.dead, player.body.position.y < -40 || player.hearts <= 0 { loseLife() }
        if player.dead, player.deadTime > 1.4 { respawn() }

        // The Sun Disc counts as touched anywhere on its visible disc, not just its center point.
        let goalReach = max(goal.size.width, goal.size.height) / 2
        if !player.dead, player.body.frame.insetBy(dx: -goalReach, dy: -goalReach).contains(goalPosition) { clearLevel() }

        for coin in coins where !coin.collected { coin.animator.update(Double(dt)) }
        for vines in breakables { vines.animator?.update(Double(dt)) }
        updateCameraAndLayers(dt: dt)
        refreshHUD()
    }

    private func updateCameraAndLayers(dt: CGFloat) {
        if !player.dead {
            rig.update(target: player.body.position, facing: player.facing, grounded: player.body.onGround, dt: dt)
        }
        cameraNode.position = CGPoint(x: (rig.position.x * 4).rounded() / 4, y: (rig.position.y * 4).rounded() / 4)
        for layer in layers { layer.update(camera: cameraNode.position, dt: dt) }
        let tunki = player.body.frame
        for plant in foreground {
            let target: CGFloat = plant.frame.insetBy(dx: 6, dy: 4).intersects(tunki) ? 0.4 : 1
            plant.alpha += (target - plant.alpha) * 0.15
        }
        if let front = layers.last {
            for node in frontNodes {
                let rect = node.frame.offsetBy(dx: front.position.x, dy: front.position.y).insetBy(dx: 10, dy: 8)
                let target: CGFloat = rect.intersects(tunki) ? 0.35 : 1
                node.alpha += (target - node.alpha) * 0.12
            }
        }
    }

    // MARK: - Rules

    /// Crest-Dash cracks stone for free; burning shadow-vines spends one Solar Meter segment.
    private func breakAhead() {
        let probe = player.body.frame.offsetBy(dx: player.dashDirection * 6, dy: 0)
        for item in breakables where !item.broken && item.rect.intersects(probe) {
            if item.kind == .shadowVines {
                guard sun >= Self.sunPerBurn else {
                    showHint("NEED SUN POWER  ·  COLLECT INTI COINS")
                    meter.run(.sequence([.moveBy(x: -2, y: 0, duration: 0.04), .moveBy(x: 4, y: 0, duration: 0.08),
                                         .moveBy(x: -2, y: 0, duration: 0.04)]))
                    continue
                }
                sun -= Self.sunPerBurn
            }
            item.breakApart(library: library)
            for (c, r) in item.cells { level.grid[c, r] = .empty }
        }
    }

    private func landOnLilies(feetBefore: CGFloat) {
        guard player.body.velocity.dy <= 0 else { return }
        for lily in lilies where lily.span.contains(player.body.position.x)
            && feetBefore >= lily.top - 1 && player.body.position.y <= lily.top {
            player.body.position.y = lily.top
            player.bounce(Tuning.lilyBounce)
            lily.squash()
        }
    }

    private func resolveEnemyContacts() {
        guard !player.dead else { return }
        let tunki = player.body.frame
        for enemy in enemies where !enemy.defeated && enemy.hitbox.intersects(tunki) {
            if player.isDashing {
                enemy.defeat()
            } else if player.body.velocity.dy < 0, player.body.position.y > enemy.hitbox.midY {
                enemy.defeat()
                player.bounce(input.jump ? Tuning.stompBounceHeld : Tuning.stompBounce)
            } else if player.isVulnerable {
                player.takeHit(from: enemy.body.position.x)
            }
        }
    }

    private func collectCoins() {
        let reach = player.body.frame.insetBy(dx: -4, dy: -2)
        for coin in coins where !coin.collected && reach.contains(coin.center) {
            coin.collect()
            coinCount += 1
            sun = min(sun + Self.sunPerCoin, Self.sunMax)
            if coinCount % 100 == 0 { lives += 1 }
        }
    }

    private func collectTumis() {
        let reach = player.body.frame.insetBy(dx: -4, dy: -4)
        for i in tumis.indices where !tumis[i].taken && reach.contains(tumis[i].center) {
            tumis[i].taken = true
            let node = tumis[i].node
            node.removeAllActions()
            node.run(.sequence([.group([.moveBy(x: 0, y: 22, duration: 0.5), .scale(to: 2.4, duration: 0.5),
                                        .fadeOut(withDuration: 0.5)]), .removeFromParent()]))
            let taken = tumis.filter(\.taken).count
            showBanner("GOLDEN TUMI", sub: "\(taken) / \(tumis.count)", hold: 1.2)
            if i < tumiSlots.count {
                tumiSlots[i].run(.sequence([.scale(to: 1.8, duration: 0.12), .scale(to: 1, duration: 0.2)]))
            }
        }
    }

    private func loseLife() {
        player.die()
        lives -= 1
    }

    private func respawn() {
        if lives < 0 {   // game over: reload the level so coins (and the sun they give) come back
            if view != nil { restart(); return }
            lives = 3
            respawnPosition = startPosition
            showBanner("TRY AGAIN", hold: 1.5)
        }
        player.respawn(at: respawnPosition)
        rig.snap(to: respawnPosition, facing: 1)
    }

    private func clearLevel() {
        cleared = true
        clearedTime = 0
        goal.removeAllActions()
        goal.run(.group([.scale(to: 2.2, duration: 0.8), .fadeAlpha(to: 0.0, duration: 1.2),
                         .rotate(byAngle: -.pi * 4, duration: 1.2)]))
        let tumiCount = tumis.filter(\.taken).count
        showBanner("SUN DISC FRAGMENT FOUND!",
                   sub: "COINS \(coinCount)   ·   TUMI \(tumiCount)/\(tumis.count)   ·   PRESS JUMP", hold: 0)
        discSlots[0].run(.sequence([.wait(forDuration: 0.6), .scale(to: 1.8, duration: 0.15), .scale(to: 1, duration: 0.25)]))
        refreshHUD()
    }

    public func restart() {
        guard let view else { return }
        if let fresh = try? GameScene() { view.presentScene(fresh, transition: .fade(withDuration: 0.4)) }
    }

    private func goToTitle() {
        guard let view else { return }
        view.presentScene(TitleScene(), transition: .fade(with: .black, duration: 0.6))
    }

    // MARK: - Keyboard

    #if os(macOS)
    public override func keyDown(with event: NSEvent) {
        guard !event.isARepeat else { return }
        if event.keyCode == 15 { restart(); return }   // R: quick restart while testing
        keyboard.press(event.keyCode)
    }

    public override func keyUp(with event: NSEvent) { keyboard.release(event.keyCode) }

    public override func flagsChanged(with event: NSEvent) { keyboard.setShift(event.modifierFlags.contains(.shift)) }
    #endif
}
