import Foundation

/// Rewrites geometry, not intent. App-specific hover targets or gesture
/// thresholds aren't present in a CGEvent recording; callers can pin those
/// events and inspect the result before saving.
enum PointerPathCleanup {
    struct Options {
        var cleanDrags = true
        var preserveRelease = true
        var pinned: Set<Int> = []
    }

    private static let idleGap: TimeInterval = 0.18
    private static let releaseTail: TimeInterval = 0.08
    private static let sampleRate = 120.0

    static func clean(_ events: [RecordedEvent], options: Options = .init()) -> [RecordedEvent] {
        guard events.count > 2,
              events.allSatisfy({ $0.time.isFinite && $0.x.isFinite && $0.y.isFinite }),
              zip(events, events.dropFirst()).allSatisfy({ $0.0.time <= $0.1.time })
        else { return events }

        var output: [RecordedEvent] = []
        output.reserveCapacity(events.count)
        let releases = options.cleanDrags ? dragReleases(events) : [:]
        var i = 0
        while i < events.count {
            let first = events[i]
            let release = releases[i]
            guard first.kind == .mouseMoved || release != nil else {
                output.append(first)
                i += 1
                continue
            }

            var end = i + 1
            while end < events.count {
                let event = events[end]
                guard event.kind == first.kind, event.flags == first.flags,
                      release == nil || releases[end] == release,
                      event.time > events[end - 1].time,
                      event.time - events[end - 1].time < idleGap else { break }
                end += 1
            }

            // Preserve the first and last sample, each pinned point and the
            // original lead-in to the preserved release tail. Never interpolate
            // across a click, scroll, modifier change, or idle gap.
            var anchor = i
            output.append(first)
            if end > i + 1 {
                let cutoff = release.map { events[$0].time - releaseTail }
                var j = i + 1
                while j < end {
                    if options.preserveRelease, let cutoff, events[j].time >= cutoff {
                        appendInterior(events, from: anchor, through: j, to: &output)
                        output.append(contentsOf: events[j..<end])
                        break
                    }
                    if options.pinned.contains(j) || j == end - 1 {
                        appendInterior(events, from: anchor, through: j, to: &output)
                        output.append(events[j])
                        anchor = j
                    }
                    j += 1
                }
            }
            i = end
        }
        return output
    }

    private static func appendInterior(_ events: [RecordedEvent], from a: Int, through b: Int,
                                       to output: inout [RecordedEvent]) {
        guard b > a + 1 else { return }
        let start = events[a], finish = events[b]
        let duration = finish.time - start.time
        // Closed detours become a hold. Non-stationary paths are a straight
        // segment with a smooth acceleration/deceleration and bounded sampling.
        guard start.location != finish.location, duration > 0 else { return }
        let count = max(2, min(4096, Int(ceil(min(4096, duration * sampleRate)))))
        for step in 1..<count {
            let t = Double(step) / Double(count)
            let eased = CGFloat(t * t * (3 - 2 * t))
            let time = start.time + duration * t
            guard time > (output.last?.time ?? start.time), time < finish.time else { continue }
            var sample = start
            sample.time = time
            sample.x = start.x + (finish.x - start.x) * eased
            sample.y = start.y + (finish.y - start.y) * eased
            output.append(sample)
        }
    }

    /// Only rewrite drag points enclosed by an observed matching button pair.
    /// A truncated capture or a button pressed twice keeps its raw drag events.
    private static func dragReleases(_ events: [RecordedEvent]) -> [Int: Int] {
        var pending: [Int64: [Int]] = [:]
        var result: [Int: Int] = [:]
        for (i, event) in events.enumerated() {
            switch event.kind {
            case .leftMouseDown: pending[0] = []
            case .rightMouseDown: pending[1] = []
            case .otherMouseDown: pending[event.mouseButton] = []
            case .leftMouseDragged: if pending.count == 1 { pending[0]?.append(i) }
            case .rightMouseDragged: if pending.count == 1 { pending[1]?.append(i) }
            case .otherMouseDragged: if pending.count == 1 { pending[event.mouseButton]?.append(i) }
            case .leftMouseUp, .rightMouseUp, .otherMouseUp:
                let button: Int64 = event.kind == .leftMouseUp ? 0 :
                    event.kind == .rightMouseUp ? 1 : event.mouseButton
                for point in pending.removeValue(forKey: button) ?? [] { result[point] = i }
            default: break
            }
        }
        return result
    }
}
