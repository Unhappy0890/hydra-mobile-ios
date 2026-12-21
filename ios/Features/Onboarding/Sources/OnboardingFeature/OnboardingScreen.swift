import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let lastStep = 3
private let swipeDistance = 56.0
private let swipeVelocity = 400.0
private let panelMaxWidth = 480.0
private let copySlide = 12.0
private let barHeight = 48.0
private let space = "onboarding"
private let noteFadeMilliseconds = 500.0

public struct OnboardingScreen: View {
    @State private var model: OnboardingViewModel

    public init(onFinished: @escaping @MainActor () -> Void, dependencies: HydraDependencies) {
        _model = State(initialValue: OnboardingViewModel(
            catalogue: dependencies.catalogue,
            session: dependencies.session,
            onFinished: onFinished
        ))
    }

    public var body: some View {
        OnboardingContent(model: model, debug: .launchArguments)
            .task { await model.start() }
    }
}

struct OnboardingDebug: Equatable {
    var step: Int?
    var clock: Double?
    var note: Note?

    enum Note: String { case failed, returning }

    static func open(_ value: String?) -> OnboardingDebug {
        guard let value, value.hasPrefix("onboarding.") else { return OnboardingDebug() }
        let state = value.dropFirst("onboarding.".count)
        switch state {
        case "signInFailed": return OnboardingDebug(step: lastStep, note: .failed)
        case "returning": return OnboardingDebug(step: lastStep, note: .returning)
        default:
            if state.hasPrefix("step"), let step = Int(state.dropFirst(4)), (1...lastStep).contains(step) {
                return OnboardingDebug(step: step)
            }
            if state.hasPrefix("splash"), let clock = Double(state.dropFirst(6)) {
                let time = min(max(clock, 0), Splash.gone)
                return OnboardingDebug(step: time >= Splash.end ? 1 : nil, clock: time)
            }
            return OnboardingDebug()
        }
    }

    static var launchArguments: OnboardingDebug {
        #if DEBUG
        open(DebugOpen.state(in: "onboarding").map { "onboarding.\($0)" })
        #else
        OnboardingDebug()
        #endif
    }
}

struct OnboardingContent: View {
    let model: OnboardingViewModel
    let debug: OnboardingDebug

    @State private var step: Int
    @State private var clock: StageClock
    @State private var panelTop: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.signInPresenter) private var signInPresenter
    @Environment(\.layoutDirection) private var layoutDirection

    init(model: OnboardingViewModel, debug: OnboardingDebug = OnboardingDebug()) {
        self.model = model
        self.debug = debug
        _step = State(initialValue: debug.step ?? 0)
        _clock = State(initialValue: StageClock(time: debug.clock ?? (debug.step == nil ? 0 : Splash.gone)))
    }

    private var signInOpen: Bool { model.state.signInOpen }
    private var enabled: Bool { step > 0 && !signInOpen }
    private var running: Bool { !reduceMotion && debug.clock == nil && !signInOpen }

    var body: some View {
        GeometryReader { safeArea in
            let insets = safeArea.safeAreaInsets
            GeometryReader { proxy in
                let size = proxy.size
                let barTop = insets.top
                let barPadding = max(barTop - 2, 0)
                let splashCenter = size.height * Splash.center
                let frame = StageFrame(width: size.width, barTop: barTop, panelTop: panelTop ?? size.height * 0.6)
                ZStack(alignment: .top) {
                    LibraryWall(
                        games: model.state.games,
                        classics: model.state.classics,
                        step: step,
                        frame: frame,
                        clock: clock,
                        scrolling: !reduceMotion && debug.clock == nil,
                        animated: !reduceMotion
                    )
                    OnboardingStage(step: step, games: model.state.games, clock: clock, frame: frame, width: size.width)
                    SplashTunnel(clock: clock)
                    StepPanel(
                        step: step,
                        failed: model.state.signInFailed || debug.note == .failed,
                        returning: model.returning || debug.note == .returning,
                        host: model.signInHost,
                        enabled: enabled,
                        onNext: { goTo(step + 1) },
                        onSignIn: { Task { await model.signIn(using: signInPresenter) } },
                        onCopyTop: { panelTop = $0 + copySlide }
                    )
                    .padding(.top, barPadding + barHeight)
                    .padding(.bottom, max(insets.bottom, 14))
                    Companion(step: step, clock: clock, splashY: splashCenter, barY: barTop + 22)
                    SplashWord(step: step, clock: clock, top: splashCenter + 70)
                    StepBar(step: step, enabled: enabled, onBack: { goTo(step - 1) }, onSkip: { goTo(lastStep) })
                        .offset(y: barPadding)
                        .accessibilitySortPriority(1)
                }
                .frame(width: size.width, height: size.height)
                .coordinateSpace(.named(space))
                .contentShape(.rect)
                .gesture(swipe, including: enabled ? .all : .subviews)
                .accessibilityElement(children: .contain)
            }
            .ignoresSafeArea()
        }
        .background(HydraColors.surfaceLowest)
        .task(id: running) {
            if running { await clock.run() }
        }
        .onChange(of: reduceMotion, initial: true) { _, still in
            if still, step == 0 {
                clock.finishSplash()
                step = 1
            }
        }
        .onChange(of: clock.splashDone) { _, done in
            if done, step == 0 { step = 1 }
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 16)
            .onEnded { value in
                let dragged = value.translation.width
                guard abs(dragged) > abs(value.translation.height) else { return }
                let velocity = value.velocity.width
                let flung = abs(velocity) > swipeVelocity
                guard flung || abs(dragged) > swipeDistance else { return }
                let forward: Double = layoutDirection == .leftToRight ? -1 : 1
                let travel = flung ? velocity : dragged
                goTo(travel * forward > 0 ? step + 1 : step - 1)
            }
    }

    private func goTo(_ target: Int) {
        guard enabled else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = reduceMotion
        withTransaction(transaction) {
            step = min(max(target, 1), lastStep)
        }
    }
}

private struct StepCopy {
    let eyebrow: String
    let title: String
    let titleEnd: String
    let body: String
}

private let copies = [
    StepCopy(
        eyebrow: String(localized: "Library", bundle: #bundle),
        title: String(localized: "Your library,", bundle: #bundle),
        titleEnd: String(localized: "in your pocket", bundle: #bundle),
        body: String(localized: "Every game in your Hydra library, with playtime and what you played last. Synced from desktop.", bundle: #bundle)
    ),
    StepCopy(
        eyebrow: String(localized: "Friends", bundle: #bundle),
        title: String(localized: "Play along", bundle: #bundle),
        titleEnd: String(localized: "with friends", bundle: #bundle),
        body: String(localized: "See what your friends are playing right now, and follow their achievements and playtime.", bundle: #bundle)
    ),
    StepCopy(
        eyebrow: String(localized: "Account", bundle: #bundle),
        title: String(localized: "onboarding_account_title", defaultValue: "Sign in", bundle: #bundle),
        titleEnd: String(localized: "to Hydra", bundle: #bundle),
        body: String(localized: "Your account brings your library, achievements and friends. New here? You can create one on the same page.", bundle: #bundle)
    ),
]

private struct StepPanel: View {
    let step: Int
    let failed: Bool
    let returning: Bool
    let host: String
    let enabled: Bool
    let onNext: () -> Void
    let onSignIn: () -> Void
    let onCopyTop: (Double) -> Void
    @State private var noteSettled = false
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CopyStack(step: step)
                .onGeometryChange(for: Double.self) { $0.frame(in: .named(space)).minY } action: { onCopyTop($0) }
            Button(action: primaryAction) {
                Text(step == lastStep ? String(localized: "onboarding_sign_in", defaultValue: "Sign in", bundle: #bundle) : String(localized: "Continue", bundle: #bundle))
                    .frame(maxWidth: .infinity, minHeight: labelHeight)
            }
            .hydraButton(.primary, size: .extraLarge)
            .fixedSize(horizontal: false, vertical: true)
            .disabled(step == 0)
            .padding(.top, 42 - copySlide)
            .opacity(step == 0 ? 0 : 1)
            .animation(.standard(500), value: step == 0)
            Footnote(failed: failed, returning: returning, host: host, visible: step == lastStep, enabled: enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .opacity(step == lastStep ? 1 : 0)
                .animation(.standard(noteFadeMilliseconds), value: step == lastStep)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: panelMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(step == 0)
        .task(id: step) {
            noteSettled = false
            guard step == lastStep else { return }
            try? await Task.sleep(for: .milliseconds(Int(noteFadeMilliseconds)))
            if !Task.isCancelled { noteSettled = true }
        }
    }

    private func primaryAction() {
        guard enabled else { return }
        if step < lastStep {
            onNext()
        } else if noteSettled {
            onSignIn()
        }
    }
}

private struct CopyStack: View {
    let step: Int
    @State private var heights: [Int: Double] = [:]

    var body: some View {
        let current = max(step, 1)
        let tallest = heights.values.max() ?? 0
        let indicatorTop = tallest - (heights[current] ?? tallest) + copySlide + 4
        ZStack(alignment: .bottomLeading) {
            ForEach(1...lastStep, id: \.self) { position in
                StepText(copy: copies[position - 1], position: position, step: step)
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { heights[position] = $0 }
            }
        }
        .overlay(alignment: .topTrailing) {
            StepIndicator(step: step)
                .offset(y: indicatorTop)
                .animation(.stage(500), value: indicatorTop)
        }
    }
}

private struct StepText: View {
    let copy: StepCopy
    let position: Int
    let step: Int
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 28

    var body: some View {
        let shown = step == position
        let slide: Double = shown ? 0 : step < position ? 1 : -1
        ViewThatFits(in: .vertical) {
            content
            ScrollView(.vertical) { content }
                .scrollIndicators(.hidden)
        }
        .offset(y: slide * copySlide)
        .animation(.stage(700), value: slide)
        .opacity(shown ? 1 : 0)
        .animation(.standard(500), value: shown)
        .zIndex(shown ? 1 : 0)
        .accessibilityHidden(!shown)
    }

    private var content: some View {
        let end = Text(copy.titleEnd).fontWeight(.light).foregroundStyle(HydraColors.placeholder)
        return VStack(alignment: .leading, spacing: 0) {
            Text(copy.eyebrow)
                .font(HydraFont.labelMedium)
                .foregroundStyle(HydraColors.secondary)
                .padding(.trailing, 72)
            Text("\(copy.title)\n\(end)")
                .font(.system(size: titleSize, weight: .bold))
                .tracking(-0.01 * titleSize)
                .foregroundStyle(HydraColors.muted)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
            Text(copy.body)
                .font(HydraFont.bodyLarge.weight(.regular))
                .foregroundStyle(HydraColors.secondary)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, copySlide)
    }
}

private struct StepIndicator: View {
    let step: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(1...lastStep, id: \.self) { position in
                RoundedRectangle(cornerRadius: 2)
                    .fill(position <= step ? HydraColors.muted : Color.white.opacity(0.16))
                    .frame(width: position == step ? 22 : 10, height: 3)
            }
        }
        .animation(.standard(400), value: step)
        .opacity(step == 0 ? 0 : 1)
        .animation(.standard(600), value: step == 0)
        .accessibilityElement()
        .accessibilityLabel(String(localized: "Step \(max(step, 1)) of \(lastStep)", bundle: #bundle))
    }
}

private struct Footnote: View {
    let failed: Bool
    let returning: Bool
    let host: String
    let visible: Bool
    let enabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                HStack(spacing: 6) {
                    HydraIconImage(.lock, size: 11, relativeTo: .caption2)
                        .accessibilityHidden(true)
                    Text("Opens \(host) in a secure window", bundle: #bundle)
                }
                .opacity(failed || returning ? 0 : 1)
                .accessibilityHidden(failed || returning)
                Text("Couldn't finish signing in. Try again.", bundle: #bundle)
                    .foregroundStyle(HydraColors.errorText)
                    .opacity(failed && !returning ? 1 : 0)
                    .accessibilityHidden(!failed || returning)
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(HydraColors.cloudText)
                    Text("Returning to Hydra…", bundle: #bundle)
                }
                .foregroundStyle(HydraColors.cloudText)
                .opacity(returning ? 1 : 0)
                .accessibilityHidden(!returning)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                FootnoteLink(title: String(localized: "Terms of use", bundle: #bundle), destination: LegalLinks.termsOfUse())
                Text(" · ")
                    .accessibilityHidden(true)
                FootnoteLink(title: String(localized: "Privacy policy", bundle: #bundle), destination: LegalLinks.privacyPolicy())
            }
            .disabled(!(visible && enabled))
        }
        .font(HydraFont.labelSmall.weight(.regular))
        .foregroundStyle(HydraColors.placeholder)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(!visible)
        .onChange(of: failed) { _, failed in
            if failed { AccessibilityNotification.Announcement(String(localized: "Couldn't finish signing in. Try again.", bundle: #bundle)).post() }
        }
    }
}

private struct FootnoteLink: View {
    let title: String
    let destination: URL

    var body: some View {
        Link(destination: destination) {
            Text(title)
                .underline()
                .foregroundStyle(HydraColors.body)
                .contentShape(.rect.inset(by: -12))
        }
        .buttonStyle(.plain)
    }
}

private struct StepBar: View {
    let step: Int
    let enabled: Bool
    let onBack: () -> Void
    let onSkip: () -> Void
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        ZStack {
            if step > 1 {
                Button(action: onBack) {
                    Label(String(localized: "Back", bundle: #bundle), hydraIcon: layoutDirection == .leftToRight ? .chevronLeft : .chevronRight)
                        .labelStyle(.iconOnly)
                }
                .hydraIconButton(.plain, tint: HydraColors.muted)
                .imageScale(.large)
                .frame(width: barHeight, height: barHeight)
                .accessibilityShowsLargeContentViewer()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 10)
            }
            if (1..<lastStep).contains(step) {
                Button(String(localized: "Skip", bundle: #bundle), action: onSkip)
                    .hydraButton(.text)
                    .padding(.horizontal, 8)
                    .frame(minWidth: barHeight, minHeight: barHeight)
                    .accessibilityShowsLargeContentViewer()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 4)
            }
        }
        .frame(height: barHeight)
        .disabled(!enabled)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .opacity(step == 0 ? 0 : 1)
        .animation(.standard(600), value: step == 0)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

#if DEBUG
extension OnboardingViewModel {
    static func preview() -> OnboardingViewModel {
        OnboardingViewModel(
            catalogue: FakeCatalogueRepository(),
            session: FakeSessionRepository(signedIn: false),
            onFinished: {}
        )
    }
}

private struct OnboardingPreview: View {
    var debug = OnboardingDebug()
    @State private var model = OnboardingViewModel.preview()

    var body: some View {
        OnboardingContent(model: model, debug: debug)
            .task { await model.start() }
            .preferredColorScheme(.dark)
    }
}

#Preview("Live: splash into step 1") {
    OnboardingPreview()
}

#Preview("Splash: tunnel") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.splash1800"))
}

#Preview("Step 1: library") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.step1"))
}

#Preview("Step 2: friends") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.step2"))
}

#Preview("Step 3: sign in") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.step3"))
}

#Preview("Step 3: sign-in failed") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.signInFailed"))
}
#endif
