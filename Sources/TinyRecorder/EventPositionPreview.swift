import AppKit
import CoreGraphics

/// Quartz events are global and top-down, while AppKit windows are bottom-up.
/// Convert relative to the matching display, not NSEvent.mouseLocation or the
/// primary display's height. Keep everything in desktop points, not pixels.
enum EventPositionMapping {
    static func windowPoint(quartz point: CGPoint, display: CGRect, screen: CGRect) -> CGPoint? {
        guard point.x.isFinite, point.y.isFinite,
              display.width > 0, display.height > 0, screen.width > 0, screen.height > 0,
              display.contains(point) else { return nil }
        return CGPoint(x: screen.minX + (point.x - display.minX) / display.width * screen.width,
                       y: screen.maxY - (point.y - display.minY) / display.height * screen.height)
    }

    static func target(_ point: CGPoint, screens: [NSScreen] = NSScreen.screens)
        -> (point: CGPoint, screen: NSScreen)? {
        for screen in screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { continue }
            let display = CGDisplayBounds(CGDirectDisplayID(number.uint32Value))
            if let location = windowPoint(quartz: point, display: display, screen: screen.frame) {
                return (location, screen)
            }
        }
        return nil
    }
}

/// A short-lived display-only panel. It never posts events or warps the cursor.
final class EventPositionPreview {
    private var panel: MarkerPanel?
    private var dismissal: DispatchWorkItem?

    @discardableResult
    func show(at quartzPoint: CGPoint) -> Bool {
        hide()
        guard let target = EventPositionMapping.target(quartzPoint) else { return false }

        let size: CGFloat = 64
        let half = size / 2
        let frame = CGRect(x: target.point.x - half, y: target.point.y - half, width: size, height: size)
        let marker = MarkerPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        marker.isReleasedWhenClosed = false
        marker.level = .floating
        marker.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        marker.backgroundColor = .clear
        marker.isOpaque = false
        marker.ignoresMouseEvents = true
        marker.hasShadow = false
        marker.isMovable = false
        marker.hidesOnDeactivate = false
        marker.contentView = MarkerView(
            frame: CGRect(origin: .zero, size: frame.size),
            extendLeft: target.screen.frame.maxX - target.point.x < 26,
            extendUp: target.point.y - target.screen.frame.minY < 30
        )
        marker.setFrame(frame, display: true)
        panel = marker
        marker.orderFrontRegardless()

        let job = DispatchWorkItem { [weak self, weak marker] in
            guard let self, let marker, self.panel === marker else { return }
            let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.18
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = duration
                marker.animator().alphaValue = 0
            }, completionHandler: { [weak self, weak marker] in
                guard let self, let marker, self.panel === marker else { return }
                self.hide()
            })
        }
        dismissal = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: job)
        return true
    }

    func hide() {
        dismissal?.cancel()
        dismissal = nil
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class MarkerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // AppKit must not move the pointer tip inward to fit the transparent frame.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class MarkerView: NSView {
    private let extendLeft: Bool
    private let extendUp: Bool

    init(frame: NSRect, extendLeft: Bool, extendUp: Bool) {
        self.extendLeft = extendLeft
        self.extendUp = extendUp
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let ring = NSBezierPath(ovalIn: CGRect(x: center.x - 8, y: center.y - 8, width: 16, height: 16))
        NSColor.systemBlue.withAlphaComponent(0.25).setFill()
        ring.fill()
        NSColor.white.withAlphaComponent(0.9).setStroke()
        ring.lineWidth = 1.5
        ring.stroke()

        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + (extendLeft ? -x : x), y: center.y + (extendUp ? -y : y))
        }
        let arrow = NSBezierPath()
        arrow.move(to: center)
        for (x, y): (CGFloat, CGFloat) in [(21, 13), (12, 15), (16, 24), (11, 26), (7, 17), (2, 23)] {
            arrow.line(to: point(x, y))
        }
        arrow.close()
        NSColor.systemBlue.setFill()
        arrow.fill()
        NSColor.white.setStroke()
        arrow.lineWidth = 2
        arrow.lineJoinStyle = .round
        arrow.stroke()
    }
}
