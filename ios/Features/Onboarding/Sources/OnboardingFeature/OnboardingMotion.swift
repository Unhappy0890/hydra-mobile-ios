import QuartzCore
import SwiftUI
import HydraDesign

enum Splash {
    static let tunnelStart = 500.0
    static let tunnelFade = 800.0
    static let end = 3_300.0
    static let gone = end + tunnelFade
    static let center = 396.0 / 844.0
}

enum Ease {
    static let stage = CubicBezierEasing(0.22, 1, 0.36, 1)
    static let standard = CubicBezierEasing(0.25, 0.1, 0.25, 1)
    static let inOut = CubicBezierEasing(0.42, 0, 0.58, 1)
    static let out = CubicBezierEasing.easeOut
}

extension Animation {
    static func stage(_ milliseconds: Double, delay: Double = 0) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: milliseconds / 1_000).delay(delay / 1_000)
    }

    static func standard(_ milliseconds: Double, delay: Double = 0) -> Animation {
        .timingCurve(0.25, 0.1, 0.25, 1, duration: milliseconds / 1_000).delay(delay / 1_000)
    }
}

func progress(_ time: Double, _ start: Double, _ duration: Double) -> Double {
    min(max((time - start) / duration, 0), 1)
}

func eased(_ time: Double, _ start: Double, _ duration: Double, _ easing: CubicBezierEasing) -> Double {
    min(max(easing(progress(time, start, duration)), 0), 1)
}

func lerp(_ from: Double, _ to: Double, _ fraction: Double) -> Double {
    from + (to - from) * fraction
}

func turn(_ time: Double, _ period: Double) -> Double {
    let fraction = (time / period).truncatingRemainder(dividingBy: 1)
    return (fraction < 0 ? fraction + 1 : fraction) * 360
}

struct Track {
    private let easing: CubicBezierEasing
    private let stops: [(at: Double, value: Double)]

    init(_ easing: CubicBezierEasing, _ stops: (Double, Double)...) {
        self.easing = easing
        self.stops = stops.map { (at: $0.0, value: $0.1) }
    }

    func at(_ progress: Double) -> Double {
        guard let next = stops.firstIndex(where: { $0.at > progress }) else { return stops.last?.value ?? 0 }
        guard next > 0 else { return stops[0].value }
        let start = stops[next - 1]
        let end = stops[next]
        return lerp(start.value, end.value, eased(progress, start.at, end.at - start.at, easing))
    }
}

@MainActor @Observable
final class StageClock {
    private(set) var time: Double
    private(set) var splashDone: Bool
    @ObservationIgnored private var last: CFTimeInterval?

    static let maxFrame = 50.0

    init(time: Double) {
        self.time = time
        splashDone = time >= Splash.end
    }

    func run() async {
        let ticker = FrameTicker(clock: self)
        let link = CADisplayLink(target: ticker, selector: #selector(FrameTicker.tick(_:)))
        link.add(to: .main, forMode: .common)
        defer {
            link.invalidate()
            last = nil
        }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3_600))
        }
    }

    func advance(to now: CFTimeInterval) {
        if let last { advance(by: (now - last) * 1_000) }
        last = now
    }

    func finishSplash() {
        time = max(time, Splash.gone)
        splashDone = true
    }

    func advance(by milliseconds: Double) {
        time += min(max(milliseconds, 0), Self.maxFrame)
        if !splashDone, time >= Splash.end { splashDone = true }
    }
}

@MainActor
private final class FrameTicker: NSObject {
    private weak var clock: StageClock?

    init(clock: StageClock) {
        self.clock = clock
    }

    @objc func tick(_ link: CADisplayLink) {
        clock?.advance(to: link.timestamp)
    }
}
