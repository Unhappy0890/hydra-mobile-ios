import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

private let pageCount = 3

/// First-entrance flow: an animated splash that hands off to three swipeable steps
/// (library, friends and progress, sign in). Signing in finishes onboarding and the app moves
/// on to Home. Android's `OnboardingRoute`.
///
/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `onboarding.page1`, `onboarding.page2`, `onboarding.page3`,
/// `onboarding.signInFailed`, `onboarding.returning`, `onboarding.intro<ms>` (e.g. `intro1600`).
public struct OnboardingScreen: View {
    @State private var model: OnboardingViewModel

    /// `onFinished` runs once someone has signed in; the app marks onboarding complete there.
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

/// The coordinate space the flying logo and the tile's logo meet in: the whole screen.
enum OnboardingSpace {
    static let name = "onboarding"
}

/// What a screen opens straight into, for screenshots and previews (Debug builds read it from
/// `-HydraOpen onboarding.<state>`; see `OnboardingScreen`).
struct OnboardingDebug: Equatable {
    /// The step to open on, 0-based.
    var page: Int?
    /// Holds the intro's clock at this many ms, to look at one frame of it.
    var clock: Double?
    /// Opens with the intro already played.
    var skipIntro = false
    var note: Note?

    enum Note: String { case failed, returning }

    /// `-HydraOpen onboarding.<state>`:
    /// - `page1`, `page2`, `page3`: that step, the intro already played;
    /// - `signInFailed`, `returning`: step 3 with that note under Sign in;
    /// - `intro<ms>`, e.g. `intro1600`: the intro held at that moment (`intro2700` is mid-flight).
    static func open(_ value: String?) -> OnboardingDebug {
        guard let value, value.hasPrefix("onboarding.") else { return OnboardingDebug() }
        let state = value.dropFirst("onboarding.".count)
        switch state {
        case "signInFailed": return OnboardingDebug(page: 2, skipIntro: true, note: .failed)
        case "returning": return OnboardingDebug(page: 2, skipIntro: true, note: .returning)
        default:
            if state.hasPrefix("page"), let step = Int(state.dropFirst(4)), (1...pageCount).contains(step) {
                return OnboardingDebug(page: step - 1, skipIntro: true)
            }
            if state.hasPrefix("intro"), let clock = Double(state.dropFirst(5)) {
                return OnboardingDebug(clock: min(max(clock, 0), Intro.end))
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

    @State private var origin = Date.now
    @State private var introStart: Date?
    /// The intro plays once per visit; not again when the screen re-renders.
    @State private var introPlayed = false
    @State private var tileBounds: CGRect?
    @State private var position: ScrollPosition
    /// The pager's position in pages (1.5 = halfway between steps 2 and 3).
    @State private var pagePosition: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.signInPresenter) private var signInPresenter

    init(model: OnboardingViewModel, debug: OnboardingDebug = OnboardingDebug()) {
        self.model = model
        self.debug = debug
        let page = min(max(debug.page ?? 0, 0), pageCount - 1)
        _position = State(initialValue: ScrollPosition(id: page))
        _pagePosition = State(initialValue: Double(page))
    }

    private var timeline: OnboardingTimeline {
        OnboardingTimeline(
            origin: origin,
            introStart: introStart,
            // Never with Reduce Motion on.
            introDone: introPlayed || reduceMotion || debug.skipIntro,
            still: reduceMotion,
            frozenClock: debug.clock
        )
    }

    /// The page closest to the pager's position; the header follows it mid-swipe, like Android's `currentPage`.
    private var currentPage: Int {
        min(max(Int(pagePosition.rounded()), 0), pageCount - 1)
    }

    var body: some View {
        // The outer reader keeps to the safe area, which is how it learns the insets; the inner one
        // covers the whole screen, as the art and the splash do.
        GeometryReader { safeArea in
            let insets = safeArea.safeAreaInsets
            GeometryReader { proxy in
                let size = proxy.size
                ZStack(alignment: .top) {
                    pager(size: size, insets: insets)
                    // Read first, as on Android, where it's the top of the screen.
                    header(topInset: insets.top)
                        .accessibilitySortPriority(1)
                    if !timeline.introDone || debug.clock != nil {
                        intro
                    }
                }
                .accessibilityElement(children: .contain)
                .frame(width: size.width, height: size.height)
                .coordinateSpace(.named(OnboardingSpace.name))
            }
            .ignoresSafeArea()
        }
        .background(HydraColors.background)
        .onAppear {
            if let page = debug.page, page > 0 { position.scrollTo(id: page) }
        }
        .onChange(of: model.state.ready, initial: true) { _, ready in
            if ready, introStart == nil { introStart = .now }
        }
        .task(id: introStart) {
            guard let introStart, !introPlayed else { return }
            let remaining = Intro.end / 1_000 - Date.now.timeIntervalSince(introStart)
            try? await Task.sleep(for: .seconds(max(0, remaining)))
            if !Task.isCancelled { introPlayed = true }
        }
    }

    // MARK: Pager

    private func pager(size: CGSize, insets: EdgeInsets) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(0..<pageCount, id: \.self) { page in
                    let visible = abs(Double(page) - pagePosition) < 1
                    TimelineView(.animation(paused: !timeline.animating || !visible)) { context in
                        OnboardingPage(
                            page: page,
                            state: model.state,
                            returning: model.returning || debug.note == .returning,
                            signInFailed: model.state.signInFailed || debug.note == .failed,
                            signInHost: model.signInHost,
                            time: timeline.time(at: context.date),
                            reveal: timeline.reveal(at: context.date),
                            insets: insets,
                            onTileLogoPlaced: { tileBounds = $0 },
                            onNext: { goTo(page + 1) },
                            onSignIn: { Task { await model.signIn(using: signInPresenter) } }
                        )
                    }
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    // VoiceOver reads the step on show; the others come with a swipe or Next.
                    .accessibilityHidden(page != currentPage)
                    .id(page)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition($position)
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollDisabled(model.state.signInOpen)
        .onScrollGeometryChange(for: Double.self) { geometry in
            geometry.contentOffset.x / max(geometry.containerSize.width, 1)
        } action: { _, position in
            pagePosition = position
        }
        .ignoresSafeArea()
    }

    private func goTo(_ page: Int) {
        let target = min(max(page, 0), pageCount - 1)
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) {
            position.scrollTo(id: target)
        }
    }

    // MARK: Header

    private func header(topInset: CGFloat) -> some View {
        TimelineView(.animation(paused: timeline.introDone && debug.clock == nil)) { context in
            OnboardingHeader(
                page: currentPage,
                topInset: topInset,
                onBack: { goTo(currentPage - 1) },
                onStep: goTo,
                onSkip: { goTo(pageCount - 1) }
            )
            .opacity(eased(timeline.reveal(at: context.date), 900, 600, Ease.standard))
        }
    }

    // MARK: Intro

    private var intro: some View {
        TimelineView(.animation(paused: !timeline.animating)) { context in
            let clock = timeline.clock(at: context.date)
            if clock < Intro.splash + Intro.reveal {
                IntroOverlay(clock: clock, games: model.state.games, tileBounds: tileBounds)
                    // The pager can't move under the splash; the reveal lets touches through.
                    .allowsHitTesting(clock < Intro.splash)
            }
        }
    }
}

// MARK: - Page

private struct OnboardingPage: View {
    let page: Int
    let state: OnboardingUiState
    let returning: Bool
    let signInFailed: Bool
    let signInHost: String
    let time: Double
    let reveal: Double
    let insets: EdgeInsets
    let onTileLogoPlaced: (CGRect) -> Void
    let onNext: () -> Void
    let onSignIn: () -> Void

    var body: some View {
        GeometryReader { proxy in
            let scale = ArtCanvas.scale(for: proxy.size)
            ZStack(alignment: .top) {
                AmbientGlow(page: page, time: time)
                    .opacity(page == 0 ? eased(reveal, 200, 1_400, Ease.standard) : 1)
                    .accessibilityHidden(true)

                art
                    .scaleEffect(scale, anchor: .top)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                    .accessibilityHidden(true)

                let entrance = page == 0 ? eased(reveal, 700, 700, Ease.pop) : 1
                let paddedCopy = copy
                    .padding(.horizontal, 24)
                    .padding(.bottom, insets.bottom + (page == 2 ? 16 : 32))
                // As on Android; when large text makes it taller than the room under the header,
                // it scrolls instead of running under the header and off the top.
                ViewThatFits(in: .vertical) {
                    paddedCopy
                    ScrollView(.vertical) { paddedCopy }
                        .defaultScrollAnchor(.bottom)
                        .scrollIndicators(.hidden)
                        .ignoresSafeArea()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.top, insets.top + OnboardingHeader.height)
                .offset(y: lerp(24, 0, entrance))
                .opacity(entrance)
            }
        }
    }

    @ViewBuilder private var art: some View {
        switch page {
        case 0:
            LibraryArt(
                games: state.games,
                time: time,
                reveal: reveal,
                showTileLogo: reveal >= Intro.landing,
                onTileLogoPlaced: onTileLogoPlaced
            )
        case 1:
            FriendsArt(games: state.games, time: time)
        default:
            CoversMarquee(games: state.games, time: time)
        }
    }

    @ViewBuilder private var copy: some View {
        VStack(alignment: .leading, spacing: 28) {
            switch page {
            case 0:
                StepText(
                    title: "Your library, in your pocket",
                    message: "Every game in your Hydra library, with playtime and what you played recently, synced from desktop."
                )
                PrimaryButton("Next", action: onNext)
            case 1:
                StepText(
                    title: "Play along with friends",
                    message: "See what your friends are playing right now, and follow your achievements and playtime in every game."
                )
                PrimaryButton("Next", action: onNext)
            default:
                StepText(
                    title: "Sign in to Hydra",
                    message: "Your Hydra account syncs your library, achievements and friends. New here? You can create one on the same page."
                )
                VStack(spacing: 10) {
                    PrimaryButton("Sign in", action: onSignIn)
                    SignInNote(failed: signInFailed, returning: returning, host: signInHost)
                    LegalLinksRow()
                }
            }
        }
    }
}

private struct StepText: View {
    let title: String
    let message: String
    /// Android's 30 sp step title (a size of its own, above `headlineMedium`), scaling with
    /// Dynamic Type like the title style.
    @ScaledMetric(relativeTo: .title) private var titleSize: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .tracking(-0.4)
                .foregroundStyle(HydraColors.muted)
            Text(message)
                .font(HydraFont.bodyLarge.weight(.regular))
                .foregroundStyle(HydraColors.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Android's 52 dp full-width `HydraButton`.
private struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    /// The extra-large button is 48 pt: a 20 pt label line and 14 pt above and below. A 24 pt
    /// label line makes it Android's 52, and it still grows with the text.
    @ScaledMetric(relativeTo: .subheadline) private var labelHeight: CGFloat = 24

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity, minHeight: labelHeight)
        }
        .hydraButton(.primary, size: .extraLarge)
    }
}

/// What the Sign in button opens, or how the last try went. The hosted page shows in the system's
/// secure sheet, which closes as soon as it hands back; "Returning to Hydra…" (on Android, in its
/// own sheet's header) shows here while the tokens are stored.
private struct SignInNote: View {
    let failed: Bool
    let returning: Bool
    let host: String

    var body: some View {
        HStack(spacing: 6) {
            if returning {
                ProgressView()
                    .controlSize(.mini)
                    .tint(HydraColors.cloudText)
                Text("Returning to Hydra…")
                    .fontWeight(.semibold)
                    .foregroundStyle(HydraColors.cloudText)
            } else if failed {
                Text("Couldn't finish signing in. Try again.")
                    .foregroundStyle(HydraColors.errorText)
            } else {
                HydraIconImage(.lock)
                    .imageScale(.small)
                    .foregroundStyle(HydraColors.placeholder)
                    .accessibilityHidden(true)
                Text("Opens \(host) in a secure window")
                    .foregroundStyle(HydraColors.placeholder)
            }
        }
        // Android's 12 sp text keeps the theme's bodyLarge weight, medium.
        .font(HydraFont.labelMedium.weight(.medium))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 28)
        .accessibilityElement(children: .combine)
        .animation(.smooth(duration: 0.25), value: returning)
        .animation(.smooth(duration: 0.25), value: failed)
    }
}

private struct LegalLinksRow: View {
    var body: some View {
        // Android's text buttons pad 12 dp a side: 24 between the words.
        HStack(spacing: 16) {
            Link("Terms of use", destination: LegalLinks.termsOfUse())
            Link("Privacy policy", destination: LegalLinks.privacyPolicy())
        }
        .hydraButton(.text(color: HydraColors.secondary))
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Header

private struct OnboardingHeader: View {
    /// Android's 64 dp header row, under the status bar.
    static let height: CGFloat = 64

    let page: Int
    let topInset: CGFloat
    let onBack: () -> Void
    let onStep: (Int) -> Void
    let onSkip: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                if page > 0 {
                    // Android's plain 48 dp back arrow.
                    Button(action: onBack) {
                        Label("Back", hydraIcon: .arrowBack)
                    }
                    .hydraIconButton(.plain, tint: HydraColors.muted)
                    .imageScale(.large)
                    .frame(width: 48, height: 48)
                    .accessibilityShowsLargeContentViewer()
                    .transition(.blurReplace)
                } else {
                    HydraLogoShape()
                        .fill(HydraColors.muted)
                        .frame(width: 30, height: 27)
                        .padding(.leading, 10)
                        .accessibilityElement()
                        .accessibilityLabel("Hydra")
                        .accessibilityAddTraits(.isImage)
                        .transition(.blurReplace)
                }
            }
            .frame(width: 96, alignment: .leading)

            HStack(spacing: 0) {
                ForEach(0..<pageCount, id: \.self) { step in
                    StepDot(step: step, selected: step == page) { onStep(step) }
                }
            }
            .frame(maxWidth: .infinity)

            ZStack(alignment: .trailing) {
                if page < pageCount - 1 {
                    // Android's text button, whose 12 dp padding puts the word 20 dp from the edge.
                    Button("Skip", action: onSkip)
                        .hydraButton(.text)
                        .accessibilityShowsLargeContentViewer()
                        .padding(.trailing, 8)
                        .transition(.blurReplace)
                }
            }
            .frame(width: 96, alignment: .trailing)
        }
        .frame(height: Self.height)
        .padding(.horizontal, 8)
        // A bar, so like the system's it stops growing at the largest non-accessibility size (a
        // long press shows the large content viewer); "Skip" fits its 96 pt slot.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, topInset)
        .background(alignment: .top) {
            // Keeps the step dots legible over the art.
            LinearGradient(
                colors: [HydraColors.background.opacity(0.8), HydraColors.background.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: topInset + 96)
            .allowsHitTesting(false)
        }
        .animation(HydraMotion.animation(.snappy(duration: 0.3), reduceMotion: reduceMotion), value: page)
    }
}

private struct StepDot: View {
    let step: Int
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            if !selected { HydraHaptics.tap() }
            action()
        } label: {
            Capsule()
                .fill(selected ? HydraColors.muted : HydraColors.muted.opacity(0.3))
                .frame(width: selected ? 22 : 8, height: 6)
                .frame(width: 30, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Step \(step + 1) of \(pageCount)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Previews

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

#Preview("Splash: covers warp in") {
    OnboardingPreview(debug: OnboardingDebug(clock: 900))
}

#Preview("Splash: mark traced") {
    OnboardingPreview(debug: OnboardingDebug(clock: 1_700))
}

#Preview("Reveal: mark flies to the tile") {
    OnboardingPreview(debug: OnboardingDebug(clock: Intro.splash + 400))
}

#Preview("Step 1: library") {
    OnboardingPreview(debug: OnboardingDebug(page: 0, skipIntro: true))
}

#Preview("Step 2: friends") {
    OnboardingPreview(debug: OnboardingDebug(page: 1, skipIntro: true))
}

#Preview("Step 3: sign in") {
    OnboardingPreview(debug: OnboardingDebug(page: 2, skipIntro: true))
}

#Preview("Step 3: sign-in failed") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.signInFailed"))
}

#Preview("Step 3: returning") {
    OnboardingPreview(debug: OnboardingDebug.open("onboarding.returning"))
}
#endif
