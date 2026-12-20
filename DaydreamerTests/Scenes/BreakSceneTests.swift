// DaydreamerTests/Scenes/BreakSceneTests.swift
import AppKit
import Defaults
import Metal
import XCTest
@testable import Daydreamer

final class BreakSceneTests: XCTestCase {
    private let size = CGSize(width: 160, height: 90)

    /// Red, green and blue of every pixel, 0 to 1.
    private func pixels(_ image: CGImage) throws -> [SIMD3<Double>] {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return stride(from: 0, to: bytes.count, by: 4).map {
            SIMD3(Double(bytes[$0]), Double(bytes[$0 + 1]), Double(bytes[$0 + 2])) / 255
        }
    }

    private func requireGPU() throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "No Metal device")
    }

    // MARK: - Definitions

    func test_builtInScenes_areTheSixShaderScenes() {
        XCTAssertEqual(
            BuiltInScenes.all.map(\.id),
            ["paperDusk", "auroraVeil", "silkSunset", "forestShafts", "starryDrift", "rainyGlass"]
        )
    }

    func test_builtInScenes_haveNamesIconsAndFallbackColors() {
        XCTAssertEqual(Set(BuiltInScenes.all.map(\.name)).count, 6)
        for scene in BuiltInScenes.all {
            XCTAssertFalse(scene.name.isEmpty, scene.id)
            XCTAssertEqual(scene.gradientColors.count, 3, scene.id)
            XCTAssertNotNil(NSImage(systemSymbolName: scene.icon, accessibilityDescription: nil), scene.icon)
        }
    }

    func test_find_mapsScenesFromOlderVersions() {
        let renamed = [
            "rainyNight": "rainyGlass", "sunsetBeach": "silkSunset",
            "forestMorning": "forestShafts", "starryNight": "starryDrift",
        ]
        for (old, new) in renamed {
            XCTAssertEqual(BuiltInScenes.find(id: old)?.id, new)
        }
        for scene in BuiltInScenes.all {
            XCTAssertEqual(BuiltInScenes.find(id: scene.id)?.id, scene.id)
        }
        XCTAssertNil(BuiltInScenes.find(id: "nonexistent"))
    }

    func test_defaultScene_isPaperDusk() {
        XCTAssertEqual(Defaults.Keys.selectedScene.defaultValue, "paperDusk")
    }

    // MARK: - Rendering

    func test_everyScene_rendersADetailedAndDarkEnoughImage() throws {
        try requireGPU()
        for scene in BuiltInScenes.all {
            XCTAssertNotNil(MetalBreakSceneRenderer(scene: scene), "\(scene.id) has no working shader")
            let image = try XCTUnwrap(MetalBreakSceneRenderer.renderThumbnail(scene: scene, size: size))
            XCTAssertEqual(image.width, 160)
            XCTAssertEqual(image.height, 90)
            let luminance = try pixels(image).map { ($0 * SIMD3(0.2126, 0.7152, 0.0722)).sum() }
            let mean = luminance.reduce(0, +) / Double(luminance.count)
            XCTAssertGreaterThan(luminance.max()! - luminance.min()!, 0.1, "\(scene.id) is flat")
            XCTAssertGreaterThan(mean, 0.01, "\(scene.id) is black")
            XCTAssertLessThan(mean, 0.45, "\(scene.id) is too bright for white text")
        }
    }

    func test_scenes_moveSmoothly() throws {
        try requireGPU()
        for scene in BuiltInScenes.all {
            let renderer = try XCTUnwrap(MetalBreakSceneRenderer(scene: scene))
            func frame(_ time: Double) throws -> [SIMD3<Double>] {
                try pixels(try XCTUnwrap(renderer.renderImage(size: size, time: time)))
            }
            func difference(_ a: [SIMD3<Double>], _ b: [SIMD3<Double>]) -> Double {
                zip(a, b).map { abs(($0 - $1).sum()) / 3 }.reduce(0, +) / Double(a.count)
            }
            let start = try frame(20)
            XCTAssertGreaterThan(difference(start, try frame(24)), 0.0005, "\(scene.id) stands still")
            XCTAssertLessThan(difference(start, try frame(20 + 1.0 / 30)), 0.01, "\(scene.id) flickers")
        }
    }

    func test_invalidRequests_returnNil() {
        let scene = BuiltInScenes.paperDusk
        XCTAssertNil(MetalBreakSceneRenderer.renderThumbnail(scene: scene, size: .zero))
        XCTAssertNil(MetalBreakSceneRenderer(scene: BreakScene(id: "nope", name: "", icon: "", gradientColors: [])))
    }

    func test_withoutAShader_thumbnailFallsBackToGradient() throws {
        let scene = BreakScene(id: "nope", name: "", icon: "", gradientColors: BuiltInScenes.silkSunset.gradientColors)
        let image = try XCTUnwrap(MetalBreakSceneRenderer.renderThumbnail(scene: scene, size: size))
        let topLeft = try XCTUnwrap(try pixels(image).first)
        XCTAssertEqual(topLeft.x, scene.gradientColors[0].r, accuracy: 0.03)
        XCTAssertEqual(topLeft.z, scene.gradientColors[0].b, accuracy: 0.03)
    }

    // MARK: - View

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        return window
    }

    func test_view_drawsOnlyWhileInAWindow() throws {
        try requireGPU()
        let view = MetalBreakSceneView(frame: NSRect(origin: .zero, size: size))
        view.configure(with: BuiltInScenes.paperDusk, renderer: MetalBreakSceneRenderer(scene: BuiltInScenes.paperDusk), reduceMotion: false)
        let metalView = try XCTUnwrap(view.metalView)
        XCTAssertEqual(metalView.preferredFramesPerSecond, 30)
        XCTAssertTrue(metalView.isPaused)

        let window = makeWindow()
        window.contentView = view
        XCTAssertFalse(metalView.isPaused)
        window.contentView = nil
        XCTAssertTrue(metalView.isPaused)

        window.contentView = view
        view.cleanup()
        XCTAssertTrue(metalView.isPaused)
        XCTAssertNil(metalView.superview)
        XCTAssertNil(view.metalView)
    }

    func test_view_reduceMotion_drawsStillFrames() throws {
        try requireGPU()
        let view = MetalBreakSceneView(frame: NSRect(origin: .zero, size: size))
        view.configure(with: BuiltInScenes.rainyGlass, renderer: MetalBreakSceneRenderer(scene: BuiltInScenes.rainyGlass), reduceMotion: true)
        let window = makeWindow()
        window.contentView = view
        let metalView = try XCTUnwrap(view.metalView)
        XCTAssertTrue(metalView.isPaused)
        XCTAssertTrue(metalView.enableSetNeedsDisplay)
    }

    func test_view_withoutRenderer_showsGradientOnly() {
        let view = MetalBreakSceneView(frame: NSRect(origin: .zero, size: size))
        view.configure(with: BuiltInScenes.paperDusk, renderer: nil)
        XCTAssertNil(view.metalView)
        XCTAssertEqual(view.layer?.sublayers?.compactMap { $0 as? CAGradientLayer }.count, 1)
        view.cleanup()
    }
}
