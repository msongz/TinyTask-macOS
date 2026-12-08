import AppKit
import XCTest
@testable import TinyRecorder

final class EventPositionMappingTests: XCTestCase {
    func testRetinaCoordinatesUsePointsNotBackingPixels() {
        let frame = CGRect(x: 0, y: 0, width: 2560, height: 1440)
        XCTAssertEqual(EventPositionMapping.windowPoint(quartz: CGPoint(x: 120.5, y: 50.5),
                                                        display: frame, screen: frame),
                       CGPoint(x: 120.5, y: 1389.5))
    }

    func testDisplayLeftAndAbovePrimaryKeepsNegativeXAndUsesLocalHeight() {
        let quartz = CGRect(x: -1920, y: -1080, width: 1920, height: 1080)
        let appKit = CGRect(x: -1920, y: 1440, width: 1920, height: 1080)
        XCTAssertEqual(EventPositionMapping.windowPoint(quartz: CGPoint(x: -1820, y: -1060),
                                                        display: quartz, screen: appKit),
                       CGPoint(x: -1820, y: 2500))
    }

    func testGapAndInvalidCoordinatesAreNotSnappedToScreenEdge() {
        let display = CGRect(x: -1280, y: 0, width: 1280, height: 800)
        XCTAssertNil(EventPositionMapping.windowPoint(quartz: CGPoint(x: -640, y: 900),
                                                      display: display, screen: display))
        XCTAssertNil(EventPositionMapping.windowPoint(quartz: CGPoint(x: CGFloat.nan, y: 0),
                                                      display: display, screen: display))
    }

    func testSharedBoundaryBelongsToOnlyOneScreen() {
        let left = CGRect(x: -1280, y: 0, width: 1280, height: 900)
        let right = CGRect(x: 0, y: 0, width: 1280, height: 900)
        let edge = CGPoint(x: 0, y: 100)
        XCTAssertNil(EventPositionMapping.windowPoint(quartz: edge, display: left, screen: left))
        XCTAssertEqual(EventPositionMapping.windowPoint(quartz: edge, display: right, screen: right),
                       CGPoint(x: 0, y: 800))
    }
}
