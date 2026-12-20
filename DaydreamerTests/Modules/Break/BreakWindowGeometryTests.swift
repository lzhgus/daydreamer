import AppKit
import SwiftUI
import XCTest
@testable import Daydreamer

@MainActor
final class BreakWindowGeometryTests: XCTestCase {
    private let leftScreen = NSRect(x: -1728, y: 0, width: 1728, height: 1117)

    private func makeWindow(on frame: NSRect, scene: BreakScene? = nil, image: NSImage? = nil) -> NSWindow {
        BreakWindowManager(appState: AppState(), eventBus: EventBus()).createBreakWindow(
            screenFrame: frame, scene: scene, backgroundImage: image,
            skipController: BreakSkipController(difficulty: .casual), onSkip: {}
        )
    }

    private func overlay(in window: NSWindow) throws -> NSHostingView<BreakOverlayView> {
        try XCTUnwrap(window.contentView?.subviews.lazy.compactMap { $0 as? NSHostingView<BreakOverlayView> }.first)
    }

    private func whiteImage() -> NSImage {
        NSImage(size: NSSize(width: 200, height: 200), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            return true
        }
    }

    func test_everyBackground_fillsScreensAtAnyOrigin() throws {
        let frames = [leftScreen, NSRect(x: 1920, y: -37, width: 1728, height: 1117), NSRect(x: 0, y: 0, width: 1920, height: 1080)]
        let backgrounds: [(BreakScene?, NSImage?)] = [(BuiltInScenes.all[0], nil), (nil, whiteImage()), (nil, nil)]
        for frame in frames {
            for (scene, image) in backgrounds {
                let window = makeWindow(on: frame, scene: scene, image: image)
                let bounds = NSRect(origin: .zero, size: frame.size)
                XCTAssertEqual(window.frame, frame)
                XCTAssertEqual(window.contentView?.frame, bounds)
                window.contentView?.layoutSubtreeIfNeeded()
                XCTAssertEqual(try overlay(in: window).frame, bounds)
                XCTAssertEqual(window.frame, frame, "Layout must not resize the window")
            }
        }
    }

    func test_missingImage_fallsBackToGradient() throws {
        XCTAssertFalse(try overlay(in: makeWindow(on: leftScreen)).rootView.hasExternalBackground)
        XCTAssertTrue(try overlay(in: makeWindow(on: leftScreen, image: whiteImage())).rootView.hasExternalBackground)
    }

    func test_blur_keepsSizeAndDoesNotDarkenEdges() throws {
        let blurred = try XCTUnwrap(BreakWindowManager.applyGaussianBlur(to: whiteImage(), radius: 40))
        let bitmap = try XCTUnwrap(blurred.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        XCTAssertEqual(bitmap.pixelsWide, bitmap.pixelsHigh)
        XCTAssertGreaterThan(bitmap.pixelsWide, 0)
        let corner = try XCTUnwrap(bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(corner.alphaComponent, 0.98)
        XCTAssertGreaterThan(corner.redComponent, 0.98)
    }
}
