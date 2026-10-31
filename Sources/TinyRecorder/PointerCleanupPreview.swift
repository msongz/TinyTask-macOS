import SwiftUI

/// Purely visual preview: this sheet never posts system input.
struct PointerCleanupPreview: View {
    struct Input: Identifiable {
        let id = UUID()
        let events: [RecordedEvent]
        let pinned: Set<Int>
        let macroID: UUID?
    }

    let input: Input
    let onApply: ([RecordedEvent], Bool) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var cleanDrags = true
    @State private var keepRelease = true
    @State private var cleaned: [RecordedEvent] = []
    @State private var stale = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.text("Clean pointer path")).font(.title2.weight(.semibold))
            Text(L10n.text("Straighten the path between waypoints without moving clicks, scrolls, or key events in time."))
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Toggle(L10n.text("Clean drag detours"), isOn: $cleanDrags)
                Toggle(L10n.text("Keep last 80 ms of drags"), isOn: $keepRelease)
                    .disabled(!cleanDrags)
            }
            HStack(spacing: 12) {
                pathPanel(L10n.text("Original"), events: input.events, color: .secondary)
                pathPanel(L10n.text("Cleaned"), events: cleaned, color: .accentColor)
            }
            Text(L10n.text("%@ selected events kept. Select hover or gesture trigger points in the editor before cleaning; the recorder cannot detect what the target app did.", String(input.pinned.count)))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if stale {
                Text(L10n.text("The macro changed while the preview was open. Close and preview again."))
                    .foregroundStyle(.red)
            }
            HStack {
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(L10n.text("Apply to Current")) { save(copy: false) }
                    .disabled(!hasChanges || stale)
                    .help(L10n.text("Use Command-Z in the editor to undo."))
                Button(L10n.text("Save as Copy")) { save(copy: true) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!hasChanges || stale)
            }
        }
        .padding(22)
        .frame(width: 620)
        .onAppear(perform: refresh)
        .onChange(of: cleanDrags) { refresh() }
        .onChange(of: keepRelease) { refresh() }
    }

    private var hasChanges: Bool { !cleaned.isEmpty && cleaned != input.events }

    private func refresh() {
        cleaned = PointerPathCleanup.clean(input.events, options: .init(
            cleanDrags: cleanDrags, preserveRelease: keepRelease, pinned: input.pinned
        ))
    }

    private func save(copy: Bool) {
        if onApply(cleaned, copy) { dismiss() } else { stale = true }
    }

    private func pathPanel(_ label: String, events: [RecordedEvent], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.headline)
            Text(L10n.text("%@ events", String(events.count))).font(.caption).foregroundStyle(.secondary)
            PointerPathPlot(events: events, bounds: PointerPathPlot.bounds(of: input.events), color: color)
                .frame(height: 160)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
                .accessibilityLabel(L10n.text("%@ pointer path", label))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PointerPathPlot: View {
    let events: [RecordedEvent]
    let bounds: CGRect
    let color: Color

    static func bounds(of events: [RecordedEvent]) -> CGRect {
        var minX = CGFloat.infinity, minY = CGFloat.infinity
        var maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        for event in events where event.kind.isMouse && event.x.isFinite && event.y.isFinite {
            minX = min(minX, event.x); minY = min(minY, event.y)
            maxX = max(maxX, event.x); maxY = max(maxY, event.y)
        }
        guard minX.isFinite else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    var body: some View {
        Canvas { context, size in
            let scale = max(0, min((size.width - 24) / bounds.width, (size.height - 24) / bounds.height))
            func point(_ event: RecordedEvent) -> CGPoint {
                CGPoint(x: size.width / 2 + (event.x - bounds.midX) * scale,
                        y: size.height / 2 + (event.y - bounds.midY) * scale)
            }
            var free = Path(), drag = Path(), clicks = Path()
            var previous: RecordedEvent?
            for event in events {
                guard event.kind.isMouse, event.x.isFinite, event.y.isFinite else {
                    previous = nil
                    continue
                }
                let p = point(event)
                switch event.kind {
                case .leftMouseDown, .rightMouseDown, .otherMouseDown:
                    clicks.addEllipse(in: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
                default: break
                }
                if let previous, previous.kind == event.kind {
                    switch event.kind {
                    case .mouseMoved: free.move(to: point(previous)); free.addLine(to: p)
                    case .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
                        drag.move(to: point(previous)); drag.addLine(to: p)
                    default: break
                    }
                }
                previous = event
            }
            context.stroke(free, with: .color(color), lineWidth: 1.3)
            context.stroke(drag, with: .color(.orange), lineWidth: 1.5)
            context.fill(clicks, with: .color(color))
        }
    }
}
