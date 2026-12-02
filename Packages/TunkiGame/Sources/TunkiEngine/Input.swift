import GameController

/// One frame of player intent, merged from keyboard, gamepad or a scripted autopilot.
public struct InputState: Sendable, Equatable {
    public var left = false
    public var right = false
    public var up = false
    public var down = false
    public var jump = false
    public var dash = false
    /// Menu confirm (Enter / Space / A) and back or pause (Esc / Start / B).
    public var confirm = false
    public var back = false

    public init(left: Bool = false, right: Bool = false, up: Bool = false, down: Bool = false,
                jump: Bool = false, dash: Bool = false, confirm: Bool = false, back: Bool = false) {
        self.left = left
        self.right = right
        self.up = up
        self.down = down
        self.jump = jump
        self.dash = dash
        self.confirm = confirm
        self.back = back
    }

    /// -1, 0 or +1.
    public var horizontal: Int { (right ? 1 : 0) - (left ? 1 : 0) }

    public static func | (a: InputState, b: InputState) -> InputState {
        InputState(left: a.left || b.left, right: a.right || b.right, up: a.up || b.up, down: a.down || b.down,
                   jump: a.jump || b.jump, dash: a.dash || b.dash, confirm: a.confirm || b.confirm, back: a.back || b.back)
    }

    /// Parses "right+jump" style scripts used by headless screenshots and tests.
    public init(script: String) {
        self.init()
        for token in script.split(separator: "+") {
            switch token {
            case "left": left = true
            case "right": right = true
            case "up": up = true
            case "down": down = true
            case "confirm": confirm = true
            case "back": back = true
            case "jump": jump = true
            case "dash": dash = true
            default: break
            }
        }
    }
}

/// Reads the first connected game controller (A jump and confirm, X / R1 dash, B back, Menu pause).
@MainActor
public enum GamepadInput {
    public static func read() -> InputState {
        guard let pad = (GCController.current ?? GCController.controllers().first)?.extendedGamepad else { return InputState() }
        let x = pad.leftThumbstick.xAxis.value + pad.dpad.xAxis.value
        let y = pad.leftThumbstick.yAxis.value + pad.dpad.yAxis.value
        return InputState(left: x < -0.4, right: x > 0.4, up: y > 0.5, down: y < -0.5,
                          jump: pad.buttonA.isPressed,
                          dash: pad.buttonX.isPressed || pad.rightShoulder.isPressed,
                          confirm: pad.buttonA.isPressed,
                          back: pad.buttonB.isPressed || pad.buttonMenu.isPressed)
    }
}
