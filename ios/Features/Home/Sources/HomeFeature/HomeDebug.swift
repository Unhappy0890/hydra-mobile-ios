#if DEBUG
import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// `-HydraOpen home.<state>` (Debug builds): what Home opens into, so states behind a tap or a
/// failure can be screenshotted on fakes. The list is on `HomeScreen`.
@MainActor @Observable
final class HomeDebug {
    enum Open: String {
        case topOfTheWeek, gamesToBeat
        case loading, noHero, catalogueError, catalogueEmpty, friends
        case scrolled, reselect
        case add, addFailed
        case searchZoom, avatarZoom
        /// Scrolls, pushes a screen over Home and pops it: Home comes back as it was.
        case pushBack
    }

    let open: Open?
    /// Tab reselects the `reselect` state has sent.
    private(set) var reselects = 0
    @ObservationIgnored private var ran = false

    init(_ value: String? = nil) {
        if let value, value.hasPrefix("home.") {
            open = Open(rawValue: String(value.dropFirst("home.".count)))
        } else {
            open = nil
        }
    }

    static var launchArgument: HomeDebug {
        HomeDebug(UserDefaults.standard.string(forKey: "HydraOpen"))
    }

    /// The state Home shows: the model's, with the requested section forced.
    func state(_ state: HomeUiState) -> HomeUiState {
        var state = state
        switch open {
        case .loading:
            return HomeUiState(me: state.me)
        case .noHero:
            state.featuredLoading = false
            state.featured = nil
        case .catalogueError:
            state.catalogue = .error
        case .catalogueEmpty:
            state.catalogue = .success([])
        case .friends:
            // No seeded friend is in a game.
            state.friendsPlaying = [
                Friend(user: FakeData.ana, presence: .inGame, currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 42)),
                Friend(user: FakeData.bruno, presence: .inGame, currentGame: CurrentGame(game: FakeData.summary(FakeData.eldenRing), sessionMinutes: 135)),
            ]
        default:
            break
        }
        return state
    }

    /// `inherited`, or a later reselect once the `reselect` state has sent one.
    func reselect(_ inherited: TabReselect) -> TabReselect {
        reselects == 0 ? inherited : TabReselect(count: inherited.count + 1_000 + reselects)
    }

    /// Plays the requested taps once.
    func run(model: HomeViewModel, addToLibrary: (Game) -> Void, showAddResult: (Game, Bool) -> Void) async {
        guard !ran else { return }
        ran = true
        switch open {
        case .topOfTheWeek:
            model.selectCategory(.topOfTheWeek)
        case .gamesToBeat:
            model.selectCategory(.gamesToBeat)
        case .add, .addFailed:
            while !Task.isCancelled {
                if case let .success(entries) = model.uiState.catalogue, let entry = entries.first(where: { !$0.inLibrary }) {
                    try? await Task.sleep(for: .seconds(1))
                    if open == .add { addToLibrary(entry.game) } else { showAddResult(entry.game, false) }
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        case .reselect:
            try? await Task.sleep(for: .seconds(3))
            reselects += 1
        default:
            break
        }
    }
}

/// The scroll and zoom states, which need `HomeContent`'s scroll position and toolbar.
struct HomeDebugContent: ViewModifier {
    let debug: HomeDebug?
    let me: UserSummary?
    private var meId: String? { me?.id }
    @Binding var position: ScrollPosition
    @Binding var zoom: String?
    @State private var pushedBack = false
    @Environment(\.navigate) private var navigate

    func body(content: Content) -> some View {
        content
            // Again once your profile is known, for the avatar.
            .task(id: meId) {
                switch debug?.open {
                case .scrolled, .reselect, .catalogueError, .catalogueEmpty, .friends:
                    guard meId != nil else { return }
                    try? await Task.sleep(for: .seconds(1))
                    // `-HydraScrollY <points>` picks another spot, e.g. for large text.
                    let custom = UserDefaults.standard.double(forKey: "HydraScrollY")
                    position.scrollTo(y: custom > 0 ? custom : debug?.open == .friends ? 380 : 900)
                case .searchZoom:
                    // Once, as a tap on the search button.
                    guard meId != nil, !pushedBack else { return }
                    pushedBack = true
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { navigate(.search) }
                case .pushBack:
                    // Once: this task stops under the pushed screen and starts again on return.
                    guard meId != nil, !pushedBack else { return }
                    pushedBack = true
                    try? await Task.sleep(for: .seconds(1))
                    position.scrollTo(y: 300)
                    try? await Task.sleep(for: .seconds(1.5))
                    zoom = "pushed"
                    Task { [zoom = $zoom] in
                        try? await Task.sleep(for: .seconds(2))
                        zoom.wrappedValue = nil
                    }
                case .avatarZoom:
                    // Once, as a tap on your avatar.
                    guard let me, !pushedBack else { return }
                    pushedBack = true
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { navigate(profileRoute(me)) }
                default:
                    break
                }
            }
            .navigationDestination(item: $zoom) { id in
                // A stand-in for any screen pushed over Home.
                HydraColors.surfaceHigh.ignoresSafeArea().navigationTitle(id)
            }
    }
}
#endif
