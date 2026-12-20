// Daydreamer/Scenes/MetalBreakSceneView.swift
import AppKit
import MetalKit
import SwiftUI

/// Draws a break scene with its fragment shader, into a view or an image.
final class MetalBreakSceneRenderer: NSObject, MTKViewDelegate {
    /// Must match `Uniforms` in BreakShaders.metal.
    private struct Uniforms {
        var resolution: SIMD2<Float>
        var time: Float
    }

    private struct GPU {
        let device: MTLDevice
        let queue: MTLCommandQueue
        let library: MTLLibrary
    }

    static let pixelFormat = MTLPixelFormat.bgra8Unorm
    /// Scenes start this far in, where their slow movements have settled into a good-looking frame.
    private static let startTime: CFTimeInterval = 20

    /// nil without a usable GPU, for example in some virtual machines. Compiled once, on first use.
    private static let gpu: GPU? = {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let url = Bundle.main.url(forResource: "BreakShaders", withExtension: "metal") else { return nil }
        do {
            let source = try String(contentsOf: url, encoding: .utf8)
            return GPU(device: device, queue: queue, library: try device.makeLibrary(source: source, options: nil))
        } catch {
            print("[BreakScene] Failed to compile shaders: \(error)")
            return nil
        }
    }()

    static var device: MTLDevice? { gpu?.device }

    private let gpu: GPU
    private let pipeline: MTLRenderPipelineState
    private let startedAt = CACurrentMediaTime()

    init?(scene: BreakScene) {
        guard let gpu = Self.gpu, let fragment = gpu.library.makeFunction(name: scene.id) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = gpu.library.makeFunction(name: "fullscreenVertex")
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = Self.pixelFormat
        guard let pipeline = try? gpu.device.makeRenderPipelineState(descriptor: descriptor) else { return nil }
        self.gpu = gpu
        self.pipeline = pipeline
    }

    /// Compiles the shaders in the background, so the first break doesn't have to wait for them.
    static func prewarm() {
        DispatchQueue.global(qos: .utility).async { _ = gpu }
    }

    // MARK: - Live view

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let commands = gpu.queue.makeCommandBuffer() else { return }
        encode(into: commands, pass: pass, size: view.drawableSize, time: CACurrentMediaTime() - startedAt + Self.startTime)
        commands.present(drawable)
        commands.commit()
    }

    private func encode(into commands: MTLCommandBuffer, pass: MTLRenderPassDescriptor, size: CGSize, time: CFTimeInterval) {
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        var uniforms = Uniforms(resolution: SIMD2(Float(size.width), Float(size.height)), time: Float(time))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    // MARK: - Still images

    /// One frame of the scene, or its gradient without a GPU. `size` is in pixels. Blocks until the
    /// frame is ready, so call it off the main thread.
    static func renderThumbnail(scene: BreakScene, size: CGSize) -> CGImage? {
        MetalBreakSceneRenderer(scene: scene)?.renderImage(size: size, time: startTime) ?? gradientImage(scene: scene, size: size)
    }

    func renderImage(size: CGSize, time: CFTimeInterval) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0 else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: width, height: height, mipmapped: false
        )
        descriptor.usage = .renderTarget
        descriptor.storageMode = .private
        let bytesPerRow = width * 4
        let aligned = (bytesPerRow + 255) / 256 * 256 // required for blits on some GPUs
        guard let texture = gpu.device.makeTexture(descriptor: descriptor),
              let buffer = gpu.device.makeBuffer(length: aligned * height, options: .storageModeShared),
              let commands = gpu.queue.makeCommandBuffer() else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        encode(into: commands, pass: pass, size: CGSize(width: width, height: height), time: time)
        guard let blit = commands.makeBlitCommandEncoder() else { return nil }
        blit.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
            sourceSize: MTLSize(width: width, height: height, depth: 1),
            to: buffer, destinationOffset: 0, destinationBytesPerRow: aligned, destinationBytesPerImage: aligned * height
        )
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }

        let data = Data(bytes: buffer.contents(), count: aligned * height)
        guard let provider = CGDataProvider(data: data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: aligned, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }

    static func gradientImage(scene: BreakScene, size: CGSize) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ),
              let gradient = CGGradient(colorsSpace: space, colors: scene.cgColors as CFArray, locations: nil) else { return nil }
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [])
        return context.makeImage()
    }
}

private extension BreakScene {
    var cgColors: [CGColor] {
        gradientColors.map { CGColor(srgbRed: $0.r, green: $0.g, blue: $0.b, alpha: 1) }
    }
}

/// Full-size animated break scene. Shows the scene's gradient when there is no GPU, and a single
/// still frame with Reduce Motion. Only draws while it is in a window.
final class MetalBreakSceneView: NSView {
    private(set) var metalView: MTKView?
    private var renderer: MetalBreakSceneRenderer?
    private var gradientLayer: CAGradientLayer?
    private var reduceMotion = false

    func configure(
        with scene: BreakScene,
        renderer: MetalBreakSceneRenderer?,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        cleanup()
        wantsLayer = true
        self.reduceMotion = reduceMotion

        let gradient = CAGradientLayer()
        gradient.frame = bounds
        gradient.colors = scene.cgColors
        gradient.startPoint = CGPoint(x: 0, y: 1)
        gradient.endPoint = CGPoint(x: 1, y: 0)
        layer?.addSublayer(gradient)
        gradientLayer = gradient

        guard let renderer else { return }
        let view = MTKView(frame: bounds, device: MetalBreakSceneRenderer.device)
        view.colorPixelFormat = MetalBreakSceneRenderer.pixelFormat
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.preferredFramesPerSecond = 30
        view.autoResizeDrawable = false // sized in layout()
        view.autoresizingMask = [.width, .height]
        view.isPaused = true
        view.enableSetNeedsDisplay = reduceMotion
        view.delegate = renderer
        addSubview(view)
        self.renderer = renderer
        metalView = view
        updateDrawableSize()
        updatePaused()
    }

    func cleanup() {
        metalView?.isPaused = true
        metalView?.delegate = nil
        metalView?.removeFromSuperview()
        metalView?.releaseDrawables()
        metalView = nil
        renderer = nil
        gradientLayer?.removeFromSuperlayer()
        gradientLayer = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePaused()
    }

    override func layout() {
        super.layout()
        gradientLayer?.frame = bounds
        updateDrawableSize()
    }

    private func updatePaused() {
        metalView?.isPaused = reduceMotion || window == nil
        if reduceMotion { metalView?.needsDisplay = true }
    }

    /// One pixel per point: the scenes are soft enough that Retina would only cost four times the GPU work.
    private func updateDrawableSize() {
        guard let metalView, bounds.width >= 1, bounds.height >= 1, metalView.drawableSize != bounds.size else { return }
        metalView.drawableSize = bounds.size
        if reduceMotion { metalView.needsDisplay = true }
    }
}

/// A break scene as a SwiftUI background.
struct BreakSceneBackground: NSViewRepresentable {
    let scene: BreakScene

    func makeNSView(context: Context) -> MetalBreakSceneView {
        let view = MetalBreakSceneView()
        view.configure(with: scene, renderer: MetalBreakSceneRenderer(scene: scene))
        return view
    }

    func updateNSView(_ view: MetalBreakSceneView, context: Context) {}

    static func dismantleNSView(_ view: MetalBreakSceneView, coordinator: ()) { view.cleanup() }
}
