# Hydra iOS: conventions for everyone working in `ios/`

The iOS app is a native Swift/SwiftUI port of the Android app in this repo, with 1:1 feature
parity. **Android is the spec**: every screen, state, action, string, edge case and API call in
the Kotlin code exists here too, unless this file says otherwise. When this file and your own
habits disagree, follow this file. When the Kotlin and this file disagree about *behaviour*, follow
the Kotlin and say so in your report.

- Minimum iOS 26, Swift 6 language mode (strict concurrency), Xcode 27. No fallbacks for older iOS.
- Apple frameworks only. One exception: PostHog's iOS SDK (`posthog-ios`) for analytics, as Android
  uses `posthog-android`. Push goes through APNs directly (no Firebase); crash reports use MetricKit.
- Design reference for every Liquid Glass surface: the design canvas
  https://claude.ai/artifact/AjaSwVYqLeqZBvjsUF6hso (tab bar, top bars, buttons, inputs, sheets).
- Dark only. English only (copy is verbatim from the Android `strings.xml` files).

## Layout

```
ios/
  Hydra.xcodeproj        app target only; App/ is a synchronized folder (new files need no project edit)
  App/                   @main, RootView, TabShell, RouteDestination, AppModel, ToastHost
  Packages/HydraKit/     UI-free, builds on macOS too (swift test on the host)
    HydraModel           ← core/model        domain types
    HydraNetwork         ← core/network      HTTPClient, HydraAPI (+ DTOs, endpoints)
    HydraData            ← core/data         repositories, session, local stores
  Packages/HydraDesign/  iOS only
    HydraDesign          ← core/designsystem tokens, glass, components
    HydraUI              ← core/ui           AppRoute, AppTab, environment actions, shared composites
  Features/<Name>/       ← feature/<name>    one package per Android feature module
```

Dependency rules (enforced by the package graph): features depend on HydraKit + HydraDesign and
**never on each other**. Cross-feature navigation goes through `AppRoute` (HydraUI); the app target
maps routes to screens in `App/RouteDestination.swift`.

## Ownership while agents work in parallel

You own only the directories your brief names. Don't edit anything else: not another feature, not
`Package.swift` files, not `HydraDependencies.swift`, not `App/`. If you need a change outside your
directories (a new `AppRoute` case, a repository method, a design component), make the smallest
change that unblocks you **inside your own directories** if possible, otherwise list the exact
change you need under "Requests" in your final report. The orchestrator applies shared changes.

The one standing exception: a data-layer brief may replace its own `pending` arguments in
`HydraData/HydraDependencies+Live.swift`.

## Kotlin → Swift mapping

| Kotlin | Swift |
|---|---|
| `data class X(...)` | `public struct X: Sendable, Hashable` with an explicit `public init` (Swift doesn't synthesize public inits) keeping Kotlin's default values |
| `enum class X` | `public enum X: String, Sendable, CaseIterable` (raw value = the API value when there is one) |
| `sealed interface/class` | `public enum` with associated values (or a protocol when cases carry behaviour) |
| `object X` with helpers | `public enum X` with `static` members |
| `X?` | `X?` |
| `Long` / `Int` / `Double` / `Float` | `Int64` / `Int` / `Double` / `Double`; keep Kotlin's units (millis stay millis) |
| `Instant` | `Date` |
| `List`/`Set`/`Map` | `[T]` / `Set<T>` / `[K: V]` |
| `suspend fun f(): T` | `func f() async throws -> T` |
| `Flow<T>` | `AsyncThrowingStream<T, any Error>` (`AsyncStream<T>` when it can't fail) |
| `StateFlow<T>` / `MutableStateFlow` | `ValueBroadcast<T>` inside, `AsyncStream<T>` from `stream()` outside (replays the current value) |
| `runCatching` / `attempt { }` | `try await attempt { }` / `attemptResult { }` (`HydraData/LoadState.swift`): never swallow `CancellationError` |
| `NotFoundException` | `NotFoundError` |
| `LoadState` | `LoadState<Value>` (`.loading`, `.loaded`, `.failed`) |
| `@Inject constructor(a, b)` | `init(a:b:)`; wire it in `HydraDependencies.live` |
| `@Serializable data class FooDto` + `@SerialName` | `public struct FooDTO: Decodable, Sendable` + `CodingKeys` |
| DataStore preferences | `UserDefaults(suiteName: "gg.hydralauncher.mobile")` behind a small protocol so tests can fake it |
| Keystore-encrypted session | Keychain (`kSecClassGenericPassword`, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) |
| `ConnectivityManager` | `NWPathMonitor` |
| OkHttp WebSocket | `URLSessionWebSocketTask` |
| Coil `AsyncImage` | `RemoteImage` (HydraDesign) |
| `stringResource(R.string.x)` | the same English text as a literal: `Text("Add to library")` |
| `pluralStringResource` | `Text("^[\(count) game](inflect: true)")` or explicit branches matching the Kotlin plurals |
| `contentDescription` | `.accessibilityLabel(...)` with the same words |

Keep Kotlin names (types, methods, parameters, cases) unless Swift naming demands otherwise
(`Dto` → `DTO`, `Url` → `URL`, `Id` → `ID` only in type names; properties stay `id`, `gameId`, `avatarURL`).
Port the KDoc comments that explain *why*; drop the ones that restate the code.

## Network layer

- `HTTPClient` (HydraNetwork) signs API requests and refreshes on 401. Don't touch auth in endpoints.
- One method per Retrofit method of `HydraApi`, **same name, parameters and defaults**, in
  `extension HydraAPI` files grouped by domain: `HydraAPI+Catalogue.swift`, `HydraAPI+Profile.swift`, …
  Steam store and steam250 calls go on `SteamStoreAPI` / `Steam250API`.
- Paths are relative with no leading slash, exactly as in the Retrofit annotation.
- Query: `query: .query(.q("take", take), .q("skip", skip))` (nil values drop out).
- Bodies: `try HTTPRequest.json(.post, "catalogue/search", body: request)`.
- `Dto?` return → `client.decodeIfPresent(...)`; `Unit`/`Response<Unit>` → `try await client.send(...)`.
- DTO fields the API may omit or send as `null` are optional, even where Kotlin gives a default; the
  mapper applies the default (`dto.count ?? 0`). Dates stay `String` and mappers parse with `HydraDates.parse`.
- Decoding tests use the JSON fixtures in `Tests/*/Fixtures` (copied from Android) via `fixture("user")`.

## Data layer

- Each repository protocol in `HydraData/Repositories/` gets the same members as its Kotlin interface,
  translated with the table above.
- Implementations: `final class Network<X>Repository: <X>Repository` (or `actor` when it holds mutable
  state). Everything is `Sendable`; protect mutable state with an actor or `Mutex` (`Synchronization`).
- Mappers (`Mappers.kt`) become `extension FooDTO { func toModel() -> Foo }` or static functions in
  `HydraData/Mapping/<Domain>Mapping.swift`, and are unit-tested like the Kotlin ones.
- Port every Kotlin test in `core/data/src/test` for the code you port (Swift Testing: `import Testing`,
  `@Test`, `#expect`). Fake the network with `StubURLProtocol`-style sessions or fake protocols.

## UI layer

Screens follow one pattern. Copy it; don't invent another.

```swift
// Entry point the app routes to. Signature is the contract in App/RouteDestination.swift.
public struct LibraryScreen: View {
    @State private var model: LibraryViewModel
    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: LibraryViewModel(library: dependencies.library))
    }
    public var body: some View {
        LibraryContent(model: model)
            .task { await model.start() }   // loading and stream observation start here, never in init
    }
}

@MainActor @Observable
final class LibraryViewModel {
    private(set) var state: LoadState<LibraryContent> = .loading
    private let library: any LibraryRepository
    init(library: any LibraryRepository) { self.library = library }   // cheap: stores dependencies only
    func start() async { for await games in library.games() { state = .loaded(...) } }
    func retry() async { ... }
}
```

- View models are `@MainActor @Observable final class`, one per Android `ViewModel`, with the same
  state and intents. Their init only stores dependencies (SwiftUI may call it more than once).
- Long-lived observation runs in `.task { }`, so it's cancelled when the screen goes away.
- Navigation: `NavigationLink(value: AppRoute.game(gameId: id))` or `@Environment(\.navigate)`.
  Tab switches: `@Environment(\.selectTab)`. Sign-in gating: `@Environment(\.account)`
  (`account.signedIn`, `account.requestSignIn()`). Snackbars: `@Environment(\.toast)`.
- Loading / error / empty states exist wherever Android has them, with the same copy and actions.
- Sheets → `.sheet` with `.presentationDetents`; `AlertDialog` → `.alert` / `.confirmationDialog`;
  `DropdownMenu` → `Menu`; snackbar → `toast`; bottom bar visibility on full-screen screens →
  `.toolbarVisibility(.hidden, for: .tabBar)`.
- Top bars: `.navigationTitle` (+ `.navigationSubtitle`), `.toolbar { ToolbarItem/ToolbarItemGroup }`.
  Toolbar buttons are glass automatically; don't add backgrounds, and never fill the bar on scroll
  (Android's fill-on-scroll becomes `.scrollEdgeEffectStyle(.soft, for: .top)`).
- Glass is for the navigation layer only (toolbars, floating buttons, sheets, menus, toasts, composer).
  Content (cards, rows, chips, covers) is never glass. Use system styles first:
  `.hydraButton(.primary | .outline | .danger | .cloud)`, `.hydraIconButton()`, then `hydraGlass()`.
- Colours and type only from `HydraColors` and `HydraFont`. No hard-coded colours, no fixed font sizes
  for text that should scale. No system blue anywhere: tint is `HydraColors.muted` (toggles: `brandTeal`).
- Every icon-only control has an accessibility label. Touch targets ≥ 44 pt.
- Motion: where Android animates (add-to-library morph, favourite burst, hero parallax), animate here
  with SwiftUI springs; respect `accessibilityReduceMotion`.
- Each screen file ends with `#Preview`s for its main states, using fake data.

## Building and testing

Use your own DerivedData folder (the brief gives one) so parallel builds don't collide, and the
simulator the brief assigns (`Hydra 1`…`Hydra 4`, iPhone 18 Pro, iOS 27).

```sh
# HydraKit: fast, on the host
cd ios/Packages/HydraKit && swift build && swift test

# HydraDesign / a feature package, for the simulator
cd ios/Packages/HydraDesign && xcodebuild -scheme HydraDesign-Package -destination 'generic/platform=iOS Simulator' -derivedDataPath <dd> build
cd ios/Features/Library && xcodebuild -scheme LibraryFeature -destination 'platform=iOS Simulator,name=Hydra 2' -derivedDataPath <dd> test

# The whole app
xcodebuild -project ios/Hydra.xcodeproj -scheme Hydra -destination 'generic/platform=iOS Simulator' -derivedDataPath <dd> build
```

Pipe build output through `grep -E 'error:|warning:|BUILD'`; the raw log is huge.

**Seeing your screens.** Debug builds launched with `-HydraFakes YES` run on `HydraDependencies.fake()`
(every repository an in-memory fake seeded with `FakeData`, signed in, onboarded), so any screen can be
reached without a server. Install the app you built and screenshot it:

```sh
xcrun simctl install "<sim>" <dd>/Build/Products/Debug-iphonesimulator/Hydra.app
xcrun simctl launch --terminate-running-process "<sim>" gg.hydralauncher.mobile -HydraFakes YES
sleep 4 && xcrun simctl io "<sim>" screenshot /path/out.png
```

Add `-HydraRoute <case>` to open a pushed screen directly (`achievements`, `leaderboardStats`,
`settings.privacy`, …; the list is in `ios/App/DebugRoutes.swift`), or `-HydraRoute tab.settings`
(`home`, `library`, `friends`, `ranking`, `settings`) to open a tab root.

Add `-HydraSignedOut YES` to see a guest, `-HydraOffline YES` to see no network, `-HydraOnboarded NO`
to see onboarding.

Fake runs start fresh; add `-HydraRestore YES` to let them restore the tab stacks saved when iOS
last ended the app (`SavedNavigation`), and `-HydraRoute` always wins over a saved stack.

Add `-HydraFail <area>[,<area>]` to make those fake repositories throw (a "no connection" error; streams of
data finish without a value), or `-HydraHang <area>[,<area>]` to make them never answer, to reach error and
loading states: `-HydraFail library,friends`, `-HydraHang notifications`. Areas: `library`, `hiddenGames` (only the
library's hidden games), `catalogue`, `friends`, `chat`, `officialChat`, `profile`, `recompilations`, `cloud`,
`leaderboards`, `screenshots`, `notifications`, `settings`, or `all`. HydraKit reads both itself (`FakeFaults`,
Debug only), and tests pass a `FakeFaults` to a fake's `init`. Add `-HydraGift YES` to put a cloud gift in the fake inbox, so
the gift prompt opens over the tabs on launch.

Screenshots from the command line can't tap, so a state behind a tap (a sheet, a dialog, a menu,
a selected tab or segment) is opened with `-HydraOpen <feature>.<state>`, for example
`-HydraOpen search.filter`. Several states combine with commas (`-HydraOpen
subpages.fixtures,compare.comparing`). Each feature reads it through HydraUI's `DebugOpen`, Debug
only, and opens that state once per launch:

```swift
#if DEBUG
.task { if DebugOpen.take("search.filter") { showFilter = true } }
#endif
```

`DebugOpen.contains(_:)` checks without consuming, and `DebugOpen.state(in: "search")` returns the
first state for a feature. Real taps, swipes and long-presses are covered by the XCUITests in
`ios/UITests/` (`HydraUITestCase.launch(route:open:signedOut:offline:extra:)`).

List the states your feature supports in a comment at the top of its entry screen.

Previews and view-model tests use the same fakes (`FakeLibraryRepository()`, `HydraDependencies.fake()`).
Look at what you built, next to the Android screen's code, and fix what's off before you report.

## Definition of done

1. Everything in the Kotlin files your brief lists is ported: no stubs, no `fatalError`, no
   `TODO` unless the brief allows it, no screens or states left out.
2. Builds with **zero warnings** (strict concurrency included) and all tests pass.
3. Tests: every Kotlin test for your code is ported, plus tests for mappers and view-model logic.
4. Only your directories changed (`git status`/`git diff --stat` to check).
5. Commit on your branch with a clear message, ending with the attribution line the brief gives.
6. Final report: branch and commit SHA; what you ported (Kotlin file → Swift file); any deviation
   from Android behaviour and why; requests for shared changes; anything you couldn't verify.
