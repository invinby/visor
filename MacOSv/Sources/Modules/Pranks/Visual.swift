import Foundation
import AppKit
import QuartzCore
import CoreGraphics
import ApplicationServices

// Visual-эффекты (extension Effect).
extension Effect {
    // MARK: visual

    static func screamer() {
        guard let image = NSImage(data: EffectAssets.screamJPEG) else { return }
        let window = EffectWindow.make(background: .black)
        let view = NSImageView(frame: window.contentView!.bounds)
        view.image = image
        view.imageScaling = .scaleProportionallyUpOrDown
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        EffectRegistry.shared.track(window, "visual")
        EffectSound.play(EffectSound.noise(0.35, amp: 0.9) + EffectSound.sweep(400, 2200, 0.8), "visual")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { EffectRegistry.shared.stop("visual") }
    }

    static func roll(_ times: Int) {
        let display = CGMainDisplayID()
        let current = CGDisplayRotation(display)
        let steps = max(1, min(times, 8))
        var index = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 1.1, repeats: true) { timer in
            index += 1
            if index > steps {
                timer.invalidate()
                return
            }
            let target = (current + 90 * Double(index)).truncatingRemainder(dividingBy: 360)
            rotate(display: display, to: target)
        }
        EffectRegistry.shared.timer(timer, "visual")
    }

    static func rotate(display: CGDirectDisplayID, to degrees: Double) {
        guard let modes = CGDisplayCopyAllDisplayModes(display, nil) as? [CGDisplayMode] else { return }
        let wantsSwap = Int(degrees / 90) % 2 == 1
        for mode in modes {
            let swapped = mode.width == mode.height ? false : (wantsSwap ? mode.width > mode.height : mode.width < mode.height)
            if swapped || Int(degrees) % 180 == 0 {
                if CGDisplaySetDisplayMode(display, mode, nil) == .success { break }
            }
        }
    }

    static func matrix() {
        let window = EffectWindow.make(background: NSColor(calibratedRed: 0, green: 0.03, blue: 0, alpha: 0.93))
        let view = MatrixView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        window.ignoresMouseEvents = false
        EffectRegistry.shared.track(window, "visual")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in view.step() }
        EffectRegistry.shared.timer(timer, "visual")
        EffectRegistry.shared.cleanup("visual") { timer.invalidate() }
    }

    static func kernelPanic() {
        let window = EffectWindow.make(background: .black)
        let text = """
        panic(cpu 2 caller 0xffffff8009a3c1f2): Kernel trap at 0xffffff8009b0e7a1, type 14=page fault, registers:
        CR0: 0x000000008001003b, CR2: 0x0000000000000010, CR3: 0x0000000001a3b000, CR4: 0x00000000003626e0
        RAX: 0x0000000000000000, RBX: 0xffffff9034a9b800, RCX: 0x0000000000000001, RDX: 0x0000000000000003
        RSP: 0xffffff90334bbd20, RBP: 0xffffff90334bbd70, RSI: 0x0000000000000001, RDI: 0xffffff9034a9b800
        R8:  0x0000000000000000, R9:  0xffffff800a1c2000, R10: 0x0000000000000000, R11: 0x0000000000000000
        R12: 0xffffff9034a9b800, R13: 0x0000000000000000, R14: 0x0000000000000000, R15: 0x0000000000000000
        RFL: 0x0000000000010282, RIP: 0xffffff8009b0e7a1, CS: 0x0000000000000008, SS: 0x0000000000000010

        Backtrace (CPU 2), Frame : Return Address
        0xffffff90334bbb90 : 0xffffff8009a1f4b1
        0xffffff90334bbbe0 : 0xffffff8009a3c1f2
        0xffffff90334bbc60 : 0xffffff8009a8b24c
        0xffffff90334bbcc0 : 0xffffff8009b0e7a1
        0xffffff90334bbd70 : 0xffffff8009c3a4f0
        0xffffff90334bbdc0 : 0xffffff8009c3a9e0
        0xffffff90334bbe20 : 0xffffff8009d1b1a2

        BSD process name corresponding to current thread: syspolicyd
        Mac OS version: 26B131
        Kernel version: Darwin Kernel Version 27.2.1

        System uptime in nanoseconds: 3849201938492
        """
        let field = EffectWindow.label(text, size: 15, color: NSColor(white: 0.88, alpha: 1), align: .left)
        field.frame = window.contentView!.bounds.insetBy(dx: 40, dy: 40)
        field.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(field)
        window.ignoresMouseEvents = false
        EffectRegistry.shared.track(window, "visual")
    }

    static func fakeUpdate() {
        let rect = NSRect(x: 0, y: 0, width: 460, height: 190)
        let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
        window.title = "Software Update"
        window.level = .screenSaver
        window.center()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let content = NSView(frame: rect)
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        let title = EffectWindow.label("Обновление macOS", size: 15, color: .labelColor, align: .left)
        title.frame = NSRect(x: 22, y: 130, width: 410, height: 22)
        let body = EffectWindow.label("Устанавливается обновление 26B131…\nНе выключайте компьютер.", size: 12, color: .secondaryLabelColor, align: .left)
        body.frame = NSRect(x: 22, y: 78, width: 410, height: 44)
        let bar = NSProgressIndicator(frame: NSRect(x: 22, y: 46, width: 410, height: 8))
        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 100
        content.addSubview(title); content.addSubview(body); content.addSubview(bar)
        window.contentView = content
        EffectRegistry.shared.track(window, "visual")
        var value = 0.0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { _ in
            value = min(99, value + Double.random(in: 0.4...2.2))
            bar.doubleValue = value
            if value >= 99 { body.stringValue = "Почти готово… ещё немного." }
        }
        EffectRegistry.shared.timer(timer, "visual")
    }

    static func invert() {
        let source = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: 28, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: 28, keyDown: false)
        down?.flags = [.maskControl, .maskAlternate, .maskCommand]
        up?.flags = [.maskControl, .maskAlternate, .maskCommand]
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static func hideIcons() {
        run("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", "false"])
        run("/usr/bin/killall", ["Finder"])
        EffectRegistry.shared.cleanup("visual") {
            run("/usr/bin/defaults", ["write", "com.apple.finder", "CreateDesktop", "-bool", "true"])
            run("/usr/bin/killall", ["Finder"])
        }
    }

    static func black() {
        let window = EffectWindow.make(background: .black)
        window.ignoresMouseEvents = true
        EffectRegistry.shared.track(window, "visual")
    }

    static func shake(times: Int) {
        for screen in NSScreen.screens {
            let window = EffectWindow.make(rect: screen.frame, background: .clear)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView?.wantsLayer = true
            let layer = CALayer()
            layer.frame = screen.frame
            layer.backgroundColor = NSColor.black.withAlphaComponent(0.001).cgColor
            window.contentView?.layer = layer
            EffectRegistry.shared.track(window, "visual")
            var tick = 0
            let timer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: true) { timer in
                tick += 1
                let dx = CGFloat(sin(Double(tick) * 1.7)) * 18
                let dy = CGFloat(cos(Double(tick) * 2.3)) * 12
                window.setFrameOrigin(NSPoint(x: screen.frame.origin.x + dx, y: screen.frame.origin.y + dy))
                if tick > times * 20 {
                    timer.invalidate()
                    window.setFrameOrigin(screen.frame.origin)
                }
            }
            EffectRegistry.shared.timer(timer, "visual")
        }
    }

}

final class MatrixView: NSView {
    private var columns: [(x: CGFloat, y: CGFloat, speed: CGFloat)] = []
    private let glyphs = Array("アイウエオカキクケコサシスセソタチツテト0123456789")

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        columns = (0..<Int(bounds.width / 18)).map { index in
            (CGFloat(index) * 18 + 6, CGFloat.random(in: -bounds.height...0), CGFloat.random(in: 6...18))
        }
    }

    func step() {
        for index in columns.indices {
            columns[index].y += columns[index].speed
            if columns[index].y > bounds.height + 40 { columns[index].y = CGFloat.random(in: -300...0) }
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedRed: 0, green: 0.05, blue: 0, alpha: 1).setFill()
        bounds.fill()
        for column in columns {
            for row in 0..<14 {
                let character = glyphs.randomElement() ?? "0"
                let alpha = CGFloat(14 - row) / 16
                NSColor(calibratedRed: 0.2, green: 1, blue: 0.4, alpha: alpha).setFill()
                String(character).draw(at: NSPoint(x: column.x, y: column.y + CGFloat(row) * 16),
                               withAttributes: [
                                .font: NSFont.monospacedSystemFont(ofSize: 14, weight: .regular),
                                .foregroundColor: NSColor(calibratedRed: 0.2, green: 1, blue: 0.4, alpha: alpha),
                               ])
            }
        }
    }
}


extension Effect {
    private static func allBlackWindows(_ make: (NSScreen) -> NSView) -> [NSWindow] {
        NSScreen.screens.map { screen in
            let window = EffectWindow.make(rect: screen.frame, background: .black)
            window.setFrame(screen.frame, display: true)
            window.contentView = make(screen)
            window.makeKeyAndOrderFront(nil)
            return window
        }
    }

    internal static func flashlight(_ args: [String: Any]) -> (() -> Void)? {
        let style = (args["style"] as? String ?? "hue").lowercased()
        let speed = max(0.1, (args["speed"] as? NSNumber)?.doubleValue ?? 1.0)
        let palette = (args["palette"] as? String ?? "rainbow").lowercased()
        var views: [FlashView] = []
        let windows = allBlackWindows { _ in
            let view = FlashView(style: style, speed: speed, palette: palette)
            views.append(view)
            return view
        }
        views.forEach { $0.start() }
        return {
            views.forEach { $0.stop() }
            windows.forEach { $0.close() }
        }
    }

    internal static func banner(_ args: [String: Any]) -> (() -> Void)? {
        let text = args["text"] as? String ?? "SYSTEM"
        let speed = max(0.5, (args["speed"] as? NSNumber)?.doubleValue ?? 6)
        let size = (args["size"] as? NSNumber)?.doubleValue ?? 96
        let color = NSColor(hex: args["color"] as? String ?? "#39ff14")
        var views: [BannerView] = []
        let windows = allBlackWindows { _ in
            let view = BannerView(text: text, speed: speed, fontSize: size, color: color)
            views.append(view)
            return view
        }
        views.forEach { $0.start() }
        return {
            views.forEach { $0.stop() }
            windows.forEach { $0.close() }
        }
    }
}

final class FlashView: NSView {
    private let style: String
    private let speed: Double
    private let palette: String
    private var phase = 0.0
    private var timer: Timer?

    init(style: String, speed: Double, palette: String) {
        self.style = style; self.speed = speed; self.palette = palette
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    func start() {
        timer = Timer(timeInterval: 0.03, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.phase += 0.03 * self.speed
            self.needsDisplay = true
        }
        RunLoop.main.add(timer!, forMode: .common)
    }
    func stop() { timer?.invalidate(); timer = nil }

    private func color() -> NSColor {
        let hue: CGFloat
        switch palette {
        case "warm": hue = 0.02 + CGFloat((sin(phase) + 1) / 2) * 0.12
        case "cool": hue = 0.5 + CGFloat((sin(phase) + 1) / 2) * 0.15
        case "mono": hue = 0.08
        default: hue = CGFloat(phase.truncatingRemainder(dividingBy: 1))
        }
        var brightness: CGFloat = 1
        switch style {
        case "pulse": brightness = CGFloat((sin(phase * 2) + 1) / 2) * 0.9 + 0.1
        case "strobe": brightness = Int(phase * 12) % 2 == 0 ? 1 : 0
        default: break
        }
        return NSColor(hue: hue, saturation: style == "strobe" ? 0.15 : 0.85, brightness: brightness, alpha: 1)
    }

    override func draw(_ dirtyRect: NSRect) {
        color().setFill()
        dirtyRect.fill()
    }
}

final class BannerView: NSView {
    private let text: String
    private let speed: Double
    private let fontSize: Double
    private let color: NSColor
    private var x: CGFloat = 0
    private var timer: Timer?

    init(text: String, speed: Double, fontSize: Double, color: NSColor) {
        self.text = text; self.speed = speed; self.fontSize = fontSize; self.color = color
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }

    func start() {
        x = bounds.width
        timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.x -= CGFloat(self.speed)
            if self.x < -self.textWidth() { self.x = self.bounds.width }
            self.needsDisplay = true
        }
        RunLoop.main.add(timer!, forMode: .common)
    }
    func stop() { timer?.invalidate(); timer = nil }

    private func attributes() -> [NSAttributedString.Key: Any] {
        [.font: NSFont.boldSystemFont(ofSize: fontSize), .foregroundColor: color]
    }
    private func textWidth() -> CGFloat { (text as NSString).size(withAttributes: attributes()).width }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill(); dirtyRect.fill()
        let size = (text as NSString).size(withAttributes: attributes())
        (text as NSString).draw(at: NSPoint(x: x, y: (bounds.height - size.height) / 2), withAttributes: attributes())
    }
}

extension NSColor {
    convenience init(hex: String) {
        var value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if value.count == 3 { value = value.map { "\($0)\($0)" }.joined() }
        var number: UInt64 = 0
        Scanner(string: value).scanHexInt64(&number)
        self.init(red: CGFloat((number >> 16) & 0xff) / 255,
                  green: CGFloat((number >> 8) & 0xff) / 255,
                  blue: CGFloat(number & 0xff) / 255, alpha: 1)
    }
}
