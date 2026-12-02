import SpriteKit
import TunkiEngine

/// Text style shared by menus and the HUD. Menlo stands in until a licensed pixel font is added.
enum UIText {
    static let font = "Menlo-Bold"
    static let gold = SKColor(red: 1.0, green: 0.84, blue: 0.32, alpha: 1)
    static let cream = SKColor(red: 1.0, green: 0.96, blue: 0.86, alpha: 1)

    /// A label with a 1-px drop shadow; use `UIText.set` to change both.
    static func label(_ text: String, size: CGFloat, color: SKColor = cream,
                      align: SKLabelHorizontalAlignmentMode = .center) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.fontSize = size
        label.fontColor = color
        label.horizontalAlignmentMode = align
        label.verticalAlignmentMode = .center
        label.text = text
        let shadow = SKLabelNode(fontNamed: font)
        shadow.fontSize = size
        shadow.fontColor = SKColor(white: 0, alpha: 0.75)
        shadow.horizontalAlignmentMode = align
        shadow.verticalAlignmentMode = .center
        shadow.text = text
        shadow.position = CGPoint(x: 1, y: -1)
        shadow.zPosition = -1
        shadow.name = "shadow"
        label.addChild(shadow)
        return label
    }

    static func set(_ label: SKLabelNode, _ text: String) {
        guard label.text != text else { return }
        label.text = text
        (label.childNode(withName: "shadow") as? SKLabelNode)?.text = text
    }
}

/// Carved-stone panel from the menu kit, stretched with a 9-slice so the greca border keeps its size.
@MainActor
func makePanel(_ library: TextureLibrary, size: CGSize) -> SKSpriteNode {
    let native = library.size("ui_panel")
    let panel = SKSpriteNode(texture: library.texture("ui_panel"), size: native)
    panel.centerRect = CGRect(x: 0.22, y: 0.22, width: 0.56, height: 0.56)
    panel.xScale = size.width / native.width
    panel.yScale = size.height / native.height
    return panel
}

/// A vertical list of stone buttons with a sun-feather cursor. Up/down move, confirm activates.
@MainActor
final class MenuList: SKNode {
    struct Item {
        let title: String
        let action: () -> Void
    }

    private let library: TextureLibrary
    private var items: [Item] = []
    private var buttons: [(SKSpriteNode, SKLabelNode)] = []
    private let cursor: SKSpriteNode
    private(set) var selected = 0
    private var pressedTime = 0.0

    init(library: TextureLibrary, items: [Item], spacing: CGFloat = 30, width: CGFloat = 112) {
        self.library = library
        cursor = SKSpriteNode(texture: library.texture("ui_cursor"), size: library.size("ui_cursor"))
        super.init()
        let buttonSize = CGSize(width: width, height: width * library.size("ui_button").height / library.size("ui_button").width)
        for (i, item) in items.enumerated() {
            let button = SKSpriteNode(texture: library.texture("ui_button"), size: buttonSize)
            button.position = CGPoint(x: 0, y: -CGFloat(i) * spacing)
            let label = UIText.label(item.title, size: 10)
            label.position = CGPoint(x: 0, y: 0.5)
            label.zPosition = 1
            button.addChild(label)
            addChild(button)
            buttons.append((button, label))
        }
        self.items = items
        cursor.zPosition = 2
        cursor.run(.repeatForever(.sequence([.moveBy(x: 3, y: 0, duration: 0.35), .moveBy(x: -3, y: 0, duration: 0.35)])))
        addChild(cursor)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Feed this frame's pressed edges (see `Edges`).
    func handle(_ pressed: InputState, dt: Double) {
        if pressedTime > 0 {
            pressedTime -= dt
            if pressedTime <= 0 { refresh(); items[selected].action() }
            return
        }
        if pressed.down { move(1) }
        if pressed.up { move(-1) }
        if pressed.confirm { press() }
    }

    func move(_ delta: Int) {
        selected = (selected + delta + items.count) % items.count
        refresh()
    }

    func press() {
        guard pressedTime <= 0 else { return }
        let (button, _) = buttons[selected]
        button.texture = library.texture("ui_button_down")
        button.run(.sequence([.scale(to: 0.94, duration: 0.05), .scale(to: 1, duration: 0.08)]))
        pressedTime = 0.14
    }

    private func refresh() {
        for (i, (button, label)) in buttons.enumerated() {
            let on = i == selected
            button.texture = library.texture(on ? "ui_button_hi" : "ui_button")
            label.fontColor = on ? UIText.gold : UIText.cream
        }
        let target = buttons[selected].0
        cursor.position = CGPoint(x: target.position.x - target.size.width / 2 - 8, y: target.position.y)
    }
}
