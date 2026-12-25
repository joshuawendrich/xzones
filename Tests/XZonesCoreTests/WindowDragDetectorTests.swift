import CoreGraphics
import Testing
@testable import XZonesCore

/// Each test is a drag scenario. `FakeServer` plays the window server: it holds the current
/// frame of each window, and the test moves or resizes windows between updates.
final class WindowDragDetectorTests {
    private final class FakeServer {
        var frames: [UInt32: CGRect] = [:]
        var pids: [UInt32: Int32] = [:]

        func add(_ id: UInt32, _ frame: CGRect) {
            frames[id] = frame
            pids[id] = 100
        }

        func window(at point: CGPoint) -> ServerWindow? {
            // Lowest id is frontmost, good enough for these tests.
            frames.keys.sorted().lazy
                .compactMap { id in self.frames[id].map { ServerWindow(id: id, pid: self.pids[id]!, frame: $0) } }
                .first { $0.frame.contains(point) }
        }

        func frame(of id: UInt32) -> CGRect? { frames[id] }

        func move(_ id: UInt32, by dx: CGFloat, _ dy: CGFloat) {
            frames[id] = frames[id]!.offsetBy(dx: dx, dy: dy)
        }
    }

    private let server = FakeServer()
    private var detector = WindowDragDetector()

    init() {
        server.add(1, CGRect(x: 100, y: 100, width: 800, height: 600))
    }

    private func press(at point: CGPoint) {
        detector.mouseDown(on: server.window(at: point))
    }

    private func drag(to point: CGPoint) {
        detector.update(cursor: point, windowAt: server.window(at:), frameOf: server.frame(of:))
    }

    @Test func titleBarDragBecomesMoving() {
        press(at: CGPoint(x: 300, y: 110))
        drag(to: CGPoint(x: 302, y: 110)) // within the drag threshold, window hasn't moved
        #expect(detector.movingWindow == nil)
        server.move(1, by: 10, 0)
        drag(to: CGPoint(x: 312, y: 110))
        #expect(detector.movingWindow?.id == 1)
        #expect(detector.movingWindow?.pid == 100)
    }

    @Test func windowThatStartsMovingLateIsStillDetected() {
        // Regression: the old heuristic gave up after 40 pt / 0.3 s without movement.
        press(at: CGPoint(x: 300, y: 110))
        for step in 1...200 {
            drag(to: CGPoint(x: 300 + CGFloat(step), y: 110))
        }
        #expect(detector.movingWindow == nil)
        server.move(1, by: 200, 0)
        drag(to: CGPoint(x: 501, y: 110))
        #expect(detector.movingWindow?.id == 1)
    }

    @Test func textSelectionNeverShowsZones() {
        press(at: CGPoint(x: 400, y: 400))
        for step in 1...100 {
            drag(to: CGPoint(x: 400 + CGFloat(step) * 3, y: 400))
        }
        #expect(detector.movingWindow == nil)
        #expect(detector.phase == .watching(ServerWindow(id: 1, pid: 100, frame: CGRect(x: 100, y: 100, width: 800, height: 600))))
    }

    @Test func resizeIsNotAMove() {
        press(at: CGPoint(x: 899, y: 699)) // bottom-right corner
        server.frames[1] = CGRect(x: 100, y: 100, width: 820, height: 620)
        drag(to: CGPoint(x: 919, y: 719))
        #expect(detector.phase == .notMoving)
        // Resizing from the top-left also moves the origin later on. It must stay a resize.
        server.frames[1] = CGRect(x: 90, y: 90, width: 830, height: 630)
        drag(to: CGPoint(x: 909, y: 709))
        #expect(detector.movingWindow == nil)
    }

    @Test func clickOnDesktopDoesNothing() {
        press(at: CGPoint(x: 5, y: 5))
        drag(to: CGPoint(x: 50, y: 50))
        #expect(detector.phase == .notMoving)
    }

    @Test func closedWindowEndsTracking() {
        press(at: CGPoint(x: 300, y: 110))
        server.frames[1] = nil
        drag(to: CGPoint(x: 310, y: 110))
        #expect(detector.phase == .notMoving)
    }

    @Test func lostMouseDownRecoversFromTheCursor() {
        // No press(): the mouse-down event never arrived.
        drag(to: CGPoint(x: 300, y: 110))
        #expect(detector.phase != .idle)
        server.move(1, by: 10, 0)
        drag(to: CGPoint(x: 310, y: 110))
        #expect(detector.movingWindow?.id == 1)
    }

    @Test func watchesTheWindowUnderTheMouseDownNotTheOneBehind() {
        server.add(2, CGRect(x: 0, y: 0, width: 2000, height: 2000)) // a big window behind window 1
        press(at: CGPoint(x: 300, y: 110))
        server.move(1, by: 500, 0) // the cursor point is now over window 2
        drag(to: CGPoint(x: 300, y: 110))
        #expect(detector.movingWindow?.id == 1)
    }

    @Test func movingStaysUntilReset() {
        press(at: CGPoint(x: 300, y: 110))
        server.move(1, by: 10, 0)
        drag(to: CGPoint(x: 310, y: 110))
        server.frames[1] = nil // even if the server stops reporting it mid-drag
        drag(to: CGPoint(x: 320, y: 110))
        #expect(detector.movingWindow?.id == 1)
        detector.reset()
        #expect(detector.phase == .idle)
    }
}
