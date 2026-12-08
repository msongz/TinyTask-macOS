import XCTest
@testable import TinyRecorder

final class PointerPathCleanupTests: XCTestCase {
    func testDirectMovementDropsLoopAndKeepsClickAndTiming() {
        let original: [RecordedEvent] = [
            event(.mouseMoved, 0, 0, 0), event(.mouseMoved, 0.10, 0, 50),
            event(.mouseMoved, 0.20, 20, 0), event(.leftMouseDown, 0.30, 20, 0),
            event(.leftMouseUp, 0.32, 20, 0)
        ]
        let cleaned = PointerPathCleanup.clean(original)
        let moves = cleaned.filter { $0.kind == .mouseMoved }
        XCTAssertGreaterThan(moves.count, 8)
        XCTAssertTrue(moves.allSatisfy { $0.y == 0 })
        XCTAssertEqual(moves.first, original.first)
        XCTAssertEqual(moves.last, original[2])
        XCTAssertEqual(Array(cleaned.suffix(2)), Array(original.suffix(2)))
        XCTAssertLessThan(moves[1].x, moves[3].x - moves[2].x)
    }

    func testClosedDetourCollapsesWithoutShorteningTheWait() {
        let original = [event(.mouseMoved, 0, 2, 3), event(.mouseMoved, 0.08, 60, 80),
                        event(.mouseMoved, 0.14, 2, 3), event(.leftMouseDown, 0.24, 2, 3)]
        XCTAssertEqual(PointerPathCleanup.clean(original), [original[0], original[2], original[3]])
    }

    func testPinnedWaypointAndPauseBoundariesSurvive() {
        let original = [event(.mouseMoved, 0, 0, 0), event(.mouseMoved, 0.05, 20, 70),
                        event(.mouseMoved, 0.10, 40, 0), event(.mouseMoved, 0.50, 60, 25),
                        event(.mouseMoved, 0.54, 70, 60), event(.mouseMoved, 0.62, 80, 25)]
        let clean = PointerPathCleanup.clean(original, options: .init(pinned: [1]))
        for index in [0, 1, 2, 3, 5] { XCTAssertTrue(clean.contains(original[index])) }
        XCTAssertFalse(clean.contains(original[4]))
        XCTAssertFalse(clean.contains { $0.time > 0.10 && $0.time < 0.50 })
    }

    func testDragLoopsAreStraightenedButReleaseSamplesSurviveByDefault() {
        let original = [event(.leftMouseDown, 0, 0, 0), event(.leftMouseDragged, 0.03, 1, 0),
                        event(.leftMouseDragged, 0.08, 25, 50), event(.leftMouseDragged, 0.12, 1, 0),
                        event(.leftMouseDragged, 0.16, 40, -50), event(.leftMouseDragged, 0.20, 1, 0),
                        event(.leftMouseDragged, 0.28, 65, 0), event(.leftMouseDragged, 0.31, 75, 8),
                        event(.leftMouseUp, 0.35, 80, 10)]
        let clean = PointerPathCleanup.clean(original)
        XCTAssertEqual(clean.first, original.first)
        XCTAssertEqual(clean.last, original.last)
        XCTAssertTrue(clean.contains { $0.kind == .leftMouseDragged && $0.x > 20 && $0.time < 0.28 })
        XCTAssertTrue(clean.filter { $0.time < 0.28 }.allSatisfy { $0.y == 0 })
        XCTAssertEqual(clean.filter { $0.time >= 0.28 }, Array(original.suffix(3)))
        XCTAssertEqual(PointerPathCleanup.clean(original, options: .init(cleanDrags: false)), original)
        XCTAssertNotEqual(PointerPathCleanup.clean(original, options: .init(preserveRelease: false))
            .filter { $0.time >= 0.28 && $0.time < 0.31 }, [original[6]])
    }

    func testScrollAndModifiersAreBarriersAndOrphanDragsRemain() {
        let original = [event(.mouseMoved, 0, 1, 1), event(.mouseMoved, 0.01, 9, 1),
                        event(.scrollWheel, 0.01, 9, 1), event(.flagsChanged, 0.02, 9, 1),
                        event(.leftMouseDragged, 0.03, 10, 2), event(.leftMouseDragged, 0.04, 40, 80),
                        event(.leftMouseDragged, 0.05, 70, 3), event(.leftMouseUp, 0.06, 70, 3)]
        XCTAssertEqual(PointerPathCleanup.clean(original), original)
    }

    func testDoesNotReorderEqualTimestampOrMoveSemanticEvents() {
        let original = [event(.mouseMoved, 0, 1, 1), event(.mouseMoved, 0, 9, 1),
                        event(.mouseMoved, 0.01, 12, 3), event(.keyDown, 0.01, 12, 3),
                        event(.keyUp, 0.01, 12, 3)]
        XCTAssertEqual(PointerPathCleanup.clean(original), original)
    }

    private func event(_ kind: RecordedEvent.Kind, _ time: Double, _ x: CGFloat, _ y: CGFloat) -> RecordedEvent {
        .init(kind: kind, time: time, x: x, y: y, keyCode: 0, flags: 0, mouseButton: 0,
              clickCount: kind == .leftMouseDown ? 1 : 0, scrollDeltaY: 0, scrollDeltaX: 0)
    }
}
