import MetalKit
import SwiftUI
import HydraDesign

struct SplashTunnel: View {
    let clock: StageClock

    var body: some View {
        let time = clock.time
        if time < Splash.gone {
            ZStack {
                TunnelView(clock: clock)
                let background = HydraColors.surfaceLowest
                RadialGradient(
                    stops: [
                        .init(color: background.opacity(0.95), location: 0),
                        .init(color: background.opacity(0.75), location: 70.0 / 170.0),
                        .init(color: background.opacity(0), location: 1),
                    ],
                    center: UnitPoint(x: 0.5, y: Splash.center),
                    startRadius: 0,
                    endRadius: 170
                )
                background.opacity(0.25)
            }
            .opacity(
                eased(time, Splash.tunnelStart, Splash.tunnelFade, Ease.standard)
                    * (1 - eased(time, Splash.end, Splash.tunnelFade, Ease.standard))
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct TunnelView: UIViewRepresentable {
    let clock: StageClock

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.isOpaque = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.autoResizeDrawable = false
        view.isUserInteractionEnabled = false
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.clock = clock
    }

    func makeCoordinator() -> TunnelRenderer {
        TunnelRenderer(clock: clock)
    }

    static func dismantleUIView(_ view: MTKView, coordinator: TunnelRenderer) {
        view.isPaused = true
        view.delegate = nil
    }
}

struct TunnelUniforms {
    var resolution: SIMD2<Float>
    var center: SIMD2<Float>
    var scale: Float
    var ratio: Float
    var time: Float
    var reveal: Float
    var drain: Float

    static let drainStart = 1.3
    static let drainSeconds = (Splash.end - Splash.tunnelStart) / 1_000 - drainStart
    static let drainDepth = 6.0

    init(width: Double, height: Double, ratio: Double, seconds: Double) {
        let grow = min(max(seconds / 1.2, 0), 1)
        let drain = min(max((seconds - Self.drainStart) / Self.drainSeconds, 0), 1)
        resolution = SIMD2(Float(width), Float(height))
        center = SIMD2(Float(width / 2), Float(height * Splash.center))
        scale = Float(min(width, height) / 2)
        self.ratio = Float(ratio)
        time = Float(seconds)
        reveal = Float(-1.4 + (1 - (1 - grow) * (1 - grow)) * 7.4)
        self.drain = Float(-4 + (1 - (1 - drain) * (1 - drain)) * Self.drainDepth)
    }
}

struct PixelRatio {
    private(set) var value: Double
    private var lastFrame: CFTimeInterval?
    private var slowFrames = 0

    static let max = 2.0
    static let min = 0.5
    static let slowFrame = 0.028
    static let slowFramesToDrop = 4

    init(screenScale: Double) {
        value = Swift.min(screenScale, Self.max)
    }

    mutating func frame(at now: CFTimeInterval) {
        if let lastFrame, now - lastFrame > Self.slowFrame {
            slowFrames += 1
        } else {
            slowFrames = 0
        }
        lastFrame = now
        if slowFrames >= Self.slowFramesToDrop, value > Self.min {
            slowFrames = 0
            value = Swift.max(value / 2, Self.min)
        }
    }
}

enum TunnelShader {
    static let source = """
#include <metal_stdlib>
using namespace metal;

struct TunnelUniforms {
    float2 resolution;
    float2 center;
    float scale;
    float ratio;
    float time;
    float reveal;
    float drain;
};

constant float TAU = 6.2831853;
constant float COUNT = 48.0;
constant float SPACING = 0.4;
constant float CHANCE = 0.42;
constant float HEAD = 0.071232;
constant float TAIL = 0.30912;

static float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

static float glslMod(float x, float y) { return x - y * floor(x / y); }

static float2 bendAt(float depth, float drift) {
    float reach = 1.0 - exp(-max(depth, 0.0) * 0.55);
    return float2(sin(drift * 0.37 + depth * 0.31), cos(drift * 0.29 + depth * 0.23)) * 0.18 * reach;
}

vertex float4 tunnelVertex(uint id [[vertex_id]]) {
    return float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0.0, 1.0);
}

fragment float4 tunnelFragment(float4 position [[position]], constant TunnelUniforms &u [[buffer(0)]]) {
    float time = u.time * 0.09;
    float drift = u.time * 0.25;
    float2 p = float2(position.x - u.center.x, u.center.y - position.y) / u.scale;
    float depth = -log(max(length(p), 1e-5));
    float2 q = p;
    for (int i = 0; i < 4; i++) {
        q = p - bendAt(depth, drift);
        depth = -log(max(length(q), 1e-5));
    }
    float r = length(q);
    float px = r * u.scale;
    float s = atan2(q.y, q.x) / TAU - sin(drift * 0.9) * 0.25 / TAU - 0.045 * sin(depth * 1.2 + drift * 0.5);
    float cell = floor(s * COUNT);
    float spacing = TAU * px / COUNT;
    float near = smoothstep(0.55, 1.25, r);
    float lineWidth = 0.78 * u.ratio;
    float width = lineWidth * (1.0 + near * 1.2);
    float soft = u.ratio * (0.55 + near * 0.9);
    float tight = u.ratio * 2.4 * (1.0 + near);
    float wide = tight * 4.5;
    float core = 1.5 * width + 0.35 * u.ratio;
    float limit = 0.5 / SPACING;
    float lines = 0.0;
    float glow = 0.0;
    for (int k = -3; k <= 3; k++) {
        float i = cell + float(k);
        float id = glslMod(i, COUNT);
        float h1 = hash(id);
        float h2 = hash(id + 17.0);
        float h3 = hash(id + 41.0);
        float h4 = hash(id + 73.0);
        float h5 = hash(id + 97.0);
        float center = (i + 0.5 + (h1 - 0.5) * 0.55) / COUNT;
        center += 0.12 * sin(depth * (0.8 + h2 * 0.9) + drift * (0.4 + h3 * 0.5) + h4 * TAU) / COUNT;
        float d = abs(s - center) * TAU * px;
        float revealed = u.reveal - h5 * 2.4;
        float drained = u.drain - h5 * 2.4;
        float visible = (1.0 - smoothstep(revealed, revealed + 0.45, depth)) * smoothstep(drained, drained + 0.45, depth);
        float shade = (1.0 + (h3 - 0.5) * 0.9) * visible;
        float reach = 1.0 - smoothstep(spacing * 1.4, spacing * 2.4, d);
        lines += (1.0 - smoothstep(width - soft, width + soft, d)) * shade;
        float x = depth * SPACING - time * 7.0 * (0.55 + h2 * 0.6) + h4 * 7.0;
        float lead = (0.5 - fract(x)) / SPACING;
        float lit = step(hash(id * 3.7 + floor(x) * 13.1), CHANCE);
        float ahead = max(-lead, 0.0) / HEAD;
        float head = exp(-ahead * ahead) * smoothstep(-limit, -limit * 0.8, lead);
        float tail = exp(-max(lead, 0.0) / TAIL) * (1.0 - smoothstep(limit * 0.55, limit, lead));
        float pulse = (lead < 0.0 ? head : tail) * lit;
        float stroke = 1.0 - smoothstep(core - soft, core + soft, d);
        float bloom = (exp(-d / tight) * 0.7 + exp(-d / wide) * 0.18) * 1.2 * reach;
        glow += pulse * (stroke * 1.5 + bloom) * shade;
    }
    float lod = 1.0 - smoothstep(1.2, 4.0, spacing);
    float present = smoothstep(1.5, 4.0, u.reveal) * (1.0 - smoothstep(2.0, 4.5, u.drain));
    float average = min(2.0 * lineWidth / max(spacing, 0.001), 1.0) * present;
    lines = mix(lines, average, lod);
    glow = mix(glow, average * 0.6 * CHANCE, lod);
    float rr = r * 0.25;
    float fade = smoothstep(0.0, 0.32, rr) * (1.0 - smoothstep(1.21, 2.2, rr));
    float light = (lines * 0.12 + glow) * 1.15 * fade;
    return float4(1.0 - exp(-light * 1.4));
}
"""

    static func library(on device: any MTLDevice) async throws -> any MTLLibrary {
        try await device.makeLibrary(source: source, options: nil)
    }
}

@MainActor
final class TunnelRenderer: NSObject, MTKViewDelegate {
    var clock: StageClock
    private var queue: (any MTLCommandQueue)?
    private var pipeline: (any MTLRenderPipelineState)?
    private var ratio: PixelRatio?

    init(clock: StageClock) {
        self.clock = clock
    }

    func attach(to view: MTKView) {
        guard let device = view.device else { return }
        let format = view.colorPixelFormat
        view.delegate = self
        Task { [weak self] in
            guard let library = try? await TunnelShader.library(on: device),
                  let vertex = library.makeFunction(name: "tunnelVertex"),
                  let fragment = library.makeFunction(name: "tunnelFragment")
            else { return }
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = vertex
            descriptor.fragmentFunction = fragment
            descriptor.colorAttachments[0].pixelFormat = format
            guard let pipeline = try? await device.makeRenderPipelineState(descriptor: descriptor) else { return }
            self?.pipeline = pipeline
            self?.queue = device.makeCommandQueue()
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let time = clock.time
        guard time >= Splash.tunnelStart, let pipeline, let queue else { return }
        let bounds = view.bounds.size
        guard bounds.width > 0, bounds.height > 0 else { return }
        var ratio = ratio ?? PixelRatio(screenScale: view.traitCollection.displayScale)
        ratio.frame(at: CACurrentMediaTime())
        self.ratio = ratio
        let wanted = CGSize(
            width: max((bounds.width * ratio.value).rounded(), 1),
            height: max((bounds.height * ratio.value).rounded(), 1)
        )
        if view.drawableSize != wanted { view.drawableSize = wanted }
        guard let pass = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        var uniforms = TunnelUniforms(
            width: wanted.width,
            height: wanted.height,
            ratio: wanted.width / bounds.width,
            seconds: (time - Splash.tunnelStart) / 1_000
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<TunnelUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}
