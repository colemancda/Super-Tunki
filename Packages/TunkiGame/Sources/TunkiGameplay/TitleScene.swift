import SpriteKit
import TunkiEngine

/// Title screen: panorama key art with a slow drift, the logo, "PRESS START", then the main menu
/// (Start, Controls, Quit) and a Controls panel.
@MainActor
public final class TitleScene: SKScene {
    private let library = Assets.library
    private let art: SKSpriteNode
    private let logo: SKSpriteNode
    private let pressStart = UIText.label("PRESS START", size: 13, color: UIText.gold)
    private var mainMenu: MenuList!
    private let controlsPanel = SKNode()
    private enum Phase { case pressStart, mainMenu, controls }
    private var phase = Phase.pressStart
    private let keyboard = Keyboard()
    private var edges = Edges()
    private var lastTime: TimeInterval?
    public var manualStepping = false

    public override init(size: CGSize = GameScene.logicalSize) {
        art = SKSpriteNode(texture: Assets.library.texture("ui_title_art"), size: CGSize(width: 480 * 1.08, height: 270 * 1.08))
        logo = SKSpriteNode(texture: Assets.library.texture("ui_logo"), size: Assets.library.size("ui_logo"))
        super.init(size: size)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .aspectFit
        backgroundColor = .black

        art.run(.repeatForever(.sequence([.moveBy(x: -14, y: 3, duration: 9), .moveBy(x: 14, y: -3, duration: 9)])))
        addChild(art)

        logo.setScale(0.78)
        logo.position = CGPoint(x: 34, y: 72)
        logo.zPosition = 10
        logo.run(.repeatForever(.sequence([.moveBy(x: 0, y: 3, duration: 1.4), .moveBy(x: 0, y: -3, duration: 1.4)])))
        addChild(logo)

        pressStart.position = CGPoint(x: 34, y: -78)
        pressStart.zPosition = 10
        pressStart.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.55), .fadeAlpha(to: 1, duration: 0.55)])))
        addChild(pressStart)

        mainMenu = MenuList(library: library, items: [
            .init(title: "START GAME") { [unowned self] in startGame() },
            .init(title: "CONTROLS") { [unowned self] in showControls(true) },
            .init(title: "QUIT") { [unowned self] in self.quitGame() },
        ], spacing: 27, width: 104)
        mainMenu.position = CGPoint(x: 34, y: -28)
        mainMenu.zPosition = 10
        mainMenu.isHidden = true
        addChild(mainMenu)

        buildControlsPanel()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private func buildControlsPanel() {
        let panel = makePanel(library, size: CGSize(width: 250, height: 168))
        controlsPanel.addChild(panel)
        let title = UIText.label("CONTROLS", size: 12, color: UIText.gold)
        title.position = CGPoint(x: 0, y: 58)
        controlsPanel.addChild(title)
        let rows = [("MOVE", "ARROWS / A D  ·  STICK"),
                    ("JUMP", "SPACE / Z  ·  A"),
                    ("GLIDE", "HOLD JUMP WHILE FALLING"),
                    ("CREST-DASH", "SHIFT / X  ·  X / R1"),
                    ("PAUSE", "ESC / P  ·  MENU")]
        for (i, row) in rows.enumerated() {
            let y = 30 - CGFloat(i) * 17
            let name = UIText.label(row.0, size: 8, color: UIText.gold, align: .left)
            name.position = CGPoint(x: -104, y: y)
            let keys = UIText.label(row.1, size: 8, align: .left)
            keys.position = CGPoint(x: -32, y: y)
            controlsPanel.addChild(name)
            controlsPanel.addChild(keys)
        }
        let back = UIText.label("BACK  (ESC / B)", size: 8)
        back.position = CGPoint(x: 0, y: -62)
        back.alpha = 0.8
        controlsPanel.addChild(back)
        controlsPanel.zPosition = 30
        controlsPanel.isHidden = true
        addChild(controlsPanel)
    }

    // MARK: - Loop

    public override func update(_ currentTime: TimeInterval) {
        guard !manualStepping else { return }
        let dt = min(currentTime - (lastTime ?? currentTime), 0.1)
        lastTime = currentTime
        step(input: keyboard.state | GamepadInput.read(), dt: dt)
    }

    /// Drives the menu with scripted input (headless screenshots).
    public func simulate(frames: Int, input: InputState) {
        for _ in 0..<frames { step(input: input, dt: 1.0 / 120) }
    }

    private func step(input: InputState, dt: Double) {
        let pressed = edges.next(input)
        switch phase {
        case .pressStart:
            if pressed.confirm || pressed.jump {
                phase = .mainMenu
                pressStart.removeFromParent()
                mainMenu.isHidden = false
                mainMenu.alpha = 0
                mainMenu.run(.fadeIn(withDuration: 0.2))
                edges.previous = input   // the same press must not also pick "Start"
            }
        case .mainMenu:
            mainMenu.handle(pressed, dt: dt)
        case .controls:
            if pressed.back || pressed.confirm { showControls(false) }
        }
    }

    private func showControls(_ show: Bool) {
        phase = show ? .controls : .mainMenu
        controlsPanel.isHidden = !show
        mainMenu.isHidden = show
        logo.alpha = show ? 0.25 : 1
    }

    private func startGame() {
        guard let view else { return }
        do {
            view.presentScene(try GameScene(), transition: .fade(with: .black, duration: 0.6))
        } catch {
            fatalError("Could not load the level: \(error)")
        }
    }

    private func quitGame() {
        #if os(macOS)
        NSApplication.shared.terminate(nil)
        #endif
    }

    // MARK: - Keyboard

    #if os(macOS)
    public override func keyDown(with event: NSEvent) { if !event.isARepeat { keyboard.press(event.keyCode) } }
    public override func keyUp(with event: NSEvent) { keyboard.release(event.keyCode) }
    public override func flagsChanged(with event: NSEvent) { keyboard.setShift(event.modifierFlags.contains(.shift)) }
    #endif
}
