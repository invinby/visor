import Foundation
import AppKit
import QuartzCore

extension Effect {
    // MARK: memes

    internal static func wallpaper(_ link: String? = nil) {
        let workspace = NSWorkspace.shared
        let screens = NSScreen.screens
        let backup = FileManager.default.temporaryDirectory.appendingPathComponent("wallbackup.json")
        let originals = screens.map { workspace.desktopImageURL(for: $0)?.absoluteString }
        if let data = try? JSONSerialization.data(withJSONObject: originals.map { (value: String?) -> Any in value ?? NSNull() }) {
            try? data.write(to: backup)
        }
        EffectRegistry.shared.cleanup("memes") { restorewallpaper() }

        var target: URL?
        if let link = link, let remote = URL(string: link), let data = try? Data(contentsOf: remote) {
            let local = FileManager.default.temporaryDirectory.appendingPathComponent("wall-download-\(abs(link.hashValue)).img")
            try? data.write(to: local)
            target = local
        }
        if target == nil {
            let image = gradient(size: CGSize(width: 1600, height: 1000), .systemPink, .systemPurple)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("wall-fallback.png")
            if let data = image.tiffRepresentation, let rep = NSBitmapImageRep(data: data),
               let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
                target = url
            }
        }
        if let target = target { for screen in screens { try? workspace.setDesktopImageURL(target, for: screen, options: [:]) } }
    }

    internal static func restorewallpaper() {
        let workspace = NSWorkspace.shared
        let backup = FileManager.default.temporaryDirectory.appendingPathComponent("wallbackup.json")
        guard let data = try? Data(contentsOf: backup),
              let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return }
        for (index, screen) in NSScreen.screens.enumerated() where index < list.count {
            if let text = list[index] as? String, let url = URL(string: text) {
                try? workspace.setDesktopImageURL(url, for: screen, options: [:])
            }
        }
        try? FileManager.default.removeItem(at: backup)
    }

    internal static func randsite() {
        let sites = ["https://neverssl.com", "https://example.com", "https://theuselessweb.com", "https://cat-bounce.com", "https://pointerpointer.com", "https://www.nyan.cat"]
        if let url = URL(string: sites.randomElement() ?? "https://example.com") { NSWorkspace.shared.open(url) }
    }

    internal static func gradient(size: CGSize, _ a: NSColor, _ b: NSColor) -> NSImage {
        let image = NSImage(size: size)
        image.lockFocus()
        NSGradient(starting: a, ending: b)?.draw(in: NSRect(origin: .zero, size: size), angle: 45)
        image.unlockFocus()
        return image
    }

    internal static func catransom() {
        let window = EffectWindow.make(background: NSColor(calibratedWhite: 0.1, alpha: 0.96))
        let text = """
        🐈  МЫ ТРЕБУЕМ

        3 пакета корма
        1 лазерную указку
        и открытую дверь

        Иначе — клавиатура.
        """
        let label = EffectWindow.label(text, size: 34, color: .white)
        label.frame = window.contentView!.bounds.insetBy(dx: 40, dy: 40)
        label.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(label)
        EffectRegistry.shared.track(window, "memes")
        EffectSound.say("мяу", voice: "Bells")
    }

    internal static func nyan() {
        let window = EffectWindow.make(background: .black)
        let view = ASCIIView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        EffectRegistry.shared.track(window, "memes")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { _ in view.step() }
        EffectRegistry.shared.timer(timer, "memes")
        EffectSound.play(EffectSound.sweep(880, 1320, 0.4), "memes")
    }

    internal static func confetti() {
        let window = EffectWindow.make(background: .clear)
        window.isOpaque = false
        window.backgroundColor = .clear
        let view = window.contentView!
        view.wantsLayer = true
        let emitter = CAEmitterLayer()
        emitter.frame = view.bounds
        emitter.emitterPosition = CGPoint(x: view.bounds.midX, y: view.bounds.maxY + 20)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: view.bounds.width, height: 2)
        emitter.beginTime = CACurrentMediaTime()
        let colors = [NSColor.systemRed, .systemGreen, .systemBlue, .systemYellow, .systemPink, .systemTeal]
        emitter.emitterCells = colors.map { color in
            let cell = CAEmitterCell()
            cell.birthRate = 18
            cell.lifetime = 8
            cell.velocity = 220
            cell.velocityRange = 140
            cell.emissionLongitude = -.pi / 2
            cell.emissionRange = .pi / 4
            cell.spin = 4
            cell.spinRange = 6
            cell.scale = 0.6
            cell.scaleRange = 0.4
            cell.contents = confettiImage(color)
            return cell
        }
        view.layer?.addSublayer(emitter)
        EffectRegistry.shared.track(window, "memes")
        DispatchQueue.main.asyncAfter(deadline: .now() + 7) { emitter.birthRate = 0 }
    }

    internal static func confettiImage(_ color: NSColor) -> CGImage? {
        let image = NSImage(size: NSSize(width: 10, height: 14))
        image.lockFocus()
        color.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 10, height: 14)).fill()
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    internal static func fakebattery() {
        let rect = NSRect(x: 0, y: 0, width: 340, height: 150)
        let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
        window.title = "Battery"
        window.level = .screenSaver
        window.center()
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let label = EffectWindow.label("🔋\nБатарея почти разряжена\nОсталось 1%", size: 17, color: .labelColor)
        label.frame = rect.insetBy(dx: 16, dy: 12)
        label.frame.origin = .zero
        window.contentView?.addSubview(label)
        EffectRegistry.shared.track(window, "memes")
        NSSound.beep()
    }

    internal static func fbilock() {
        let window = EffectWindow.make(background: NSColor(calibratedRed: 0.02, green: 0.02, blue: 0.05, alpha: 0.98))
        let seal = EffectWindow.label("★", size: 120, color: NSColor(calibratedRed: 0.85, green: 0.7, blue: 0.2, alpha: 1))
        seal.frame = NSRect(x: 0, y: window.frame.height - 320, width: window.frame.width, height: 160)
        seal.autoresizingMask = [.width]
        let title = EffectWindow.label("FEDERAL BUREAU OF INVESTIGATION", size: 30, color: .white)
        title.frame = NSRect(x: 0, y: window.frame.height - 400, width: window.frame.width, height: 60)
        title.autoresizingMask = [.width]
        let body = EffectWindow.label("Устройство заблокировано.\nНе выключайте компьютер.", size: 18, color: NSColor(white: 0.8, alpha: 1))
        body.frame = NSRect(x: 0, y: window.frame.height / 2 - 60, width: window.frame.width, height: 120)
        body.autoresizingMask = [.width]
        window.contentView?.addSubview(seal); window.contentView?.addSubview(title); window.contentView?.addSubview(body)
        EffectRegistry.shared.track(window, "memes")
        EffectSound.play(EffectSound.sweep(160, 80, 1.2), "memes")
    }

    internal static func asciirickroll() {
        let window = EffectWindow.make(background: .black)
        let view = ASCIIView(frame: window.contentView!.bounds)
        view.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(view)
        EffectRegistry.shared.track(window, "memes")
        let timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { _ in view.step() }
        EffectRegistry.shared.timer(timer, "memes")
    }
    }

final class ASCIIView: NSView {
    private var offset: CGFloat = 0
    private let lines = [
        "  ~-~  NYAN  ~-~",
        "  /\\_/\\   ",
        " ( o.o )  ",
        "  > ^ <   ",
        " 1234567890",
        " ==== SYSTEM ====",
        " ~-~-~-~-~-~ ",
    ]

    func step() {
        offset += 3
        if offset > bounds.height + 200 { offset = 0 }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        bounds.fill()
        let colors: [NSColor] = [.systemPink, .systemOrange, .systemYellow, .systemGreen, .systemBlue, .systemPurple]
        for (row, _) in lines.enumerated() {
            let y = bounds.height - offset + CGFloat(row) * 40
            for repeatIndex in 0..<3 {
                let x = bounds.midX - 80
                lines[row].draw(at: NSPoint(x: x, y: y + CGFloat(repeatIndex) * 2),
                                withAttributes: [
                                    .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .bold),
                                    .foregroundColor: colors[(row + repeatIndex) % colors.count],
                                ])
            }
        }
    }
}

private extension Int {
    func times(_ block: () -> Void) {
        guard self > 0 else { return }
        for _ in 0..<self { block() }
    }
}
