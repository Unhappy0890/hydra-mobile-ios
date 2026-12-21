import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Bottom sheets the Library tab can show; one at a time. Android's `LibrarySheet`, plus the form
/// dialogs (name, playtime, reset achievements) that need inline validation and so can't be alerts.
enum LibrarySheet: Identifiable, Hashable {
    case gameActions(String)
    case gameCollection(String)
    case sortFilter
    case collectionOptions(String)
    case reorderCollection(String)
    case createCollection(addGameId: String?)
    case renameCollection(String)
    case resetAchievements(String)
    case updatePlaytime(String)
    case resetPlaytime(String)

    var id: Self { self }
}

/// Plain yes/no questions, shown as system alerts.
enum LibraryAlert: Identifiable, Hashable {
    case removeGame(String)
    case deleteCollection(String)
    case resetCollectionOrder(String)

    var id: Self { self }
}

/// What's open on the Library tab. Android's `sheet`, `dialog` and `properties` state.
@MainActor @Observable
final class LibraryNav {
    var sheet: LibrarySheet?
    var alert: LibraryAlert?
    /// The game whose Properties page is pushed.
    var properties: String?
    private var afterSheet: (() -> Void)?
    /// A sheet is on its way out; further taps on it are ignored.
    private(set) var dismissing = false

    /// Android's `dismiss(then)`: closes the sheet, then runs `then` once it's gone, so an alert or
    /// the next sheet never fights the one leaving. A second tap while the sheet animates away is
    /// ignored, as Android's `dismissing` guard does.
    func closeSheet(then: @escaping () -> Void = {}) {
        guard !dismissing else { return }
        guard sheet != nil else { return then() }
        dismissing = true
        afterSheet = then
        sheet = nil
    }

    func sheetDismissed() {
        dismissing = false
        let next = afterSheet
        afterSheet = nil
        next?()
    }
}

typealias SheetDismiss = @MainActor (@escaping () -> Void) -> Void

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// Debug states (`-HydraOpen library.<state>`, see `LibraryDebug.swift`): `sortFilter`,
/// `sortFilterCustom` (a custom collection selected: Custom sort, Reorder), `gameActions`,
/// `gameCollection`, `collectionOptions`, `reorder`, `createCollection`, `renameCollection`,
/// `deleteCollection`, `resetOrder`, `removeGame`, `removed` (the Undo toast), `properties`,
/// `properties.<cover|hero|logo|icon>`, `updatePlaytime`, `resetPlaytime`, `resetAchievements`,
/// `resetAchievementsRA` (a classic), `propertiesRemove`, `search`, `suggestions`, `searchSubmitted` (a recent search picked), `noResults`,
/// `emptyCollection` (Backlog, which holds no games), `restored` (filters and a query brought back
/// after iOS ended the app). Hidden games: `-HydraOpen hiddenGames.<loading|error>`.
public struct LibraryScreen: View {
    @State private var model: LibraryViewModel
    @State private var nav = LibraryNav()
    /// The filters, kept when iOS ends the app in the background (Android's `SavedStateHandle`).
    @SceneStorage("library.filters") private var savedFilters = Data()
    private let dependencies: HydraDependencies

    public init(dependencies: HydraDependencies) {
        self.init(dependencies: dependencies, library: dependencies.library)
    }

    /// `library` is swappable so previews can show an empty library.
    init(dependencies: HydraDependencies, library: any LibraryRepository) {
        self.dependencies = dependencies
        _model = State(initialValue: LibraryViewModel(
            library: library,
            searchHistory: dependencies.librarySearchHistory,
            profile: dependencies.profile,
            networkMonitor: dependencies.networkMonitor,
            displayPreferences: dependencies.displayPreferences
        ))
    }

    public var body: some View {
        LibraryRoot(model: model, nav: nav, dependencies: dependencies)
            .task {
                model.restore(restoredFilters)
                await model.start()
            }
            .onChange(of: model.savedFilters) { _, filters in savedFilters = filters.encoded }
    }

    private var restoredFilters: LibrarySavedFilters? {
        #if DEBUG
        if let filters = LibraryDebug.restoredFilters { return filters }
        #endif
        return LibrarySavedFilters.decoded(savedFilters)
    }
}

/// The tab's content plus everything it presents.
struct LibraryRoot: View {
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    let dependencies: HydraDependencies
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    var body: some View {
        LibraryContent(model: model, nav: nav)
            .libraryPresentations(model: model, nav: nav, active: nav.properties == nil)
            .navigationDestination(item: $nav.properties) { gameId in
                GamePropertiesPage(gameId: gameId, model: model, nav: nav, dependencies: dependencies)
            }
            .onChange(of: model.messages, initial: true) {
                for message in model.takeMessages() { toast(Toast(message.text, style: message.style)) }
            }
    }
}

// MARK: - Presentations

extension View {
    /// Sheets and alerts for the Library tab. Attached to the tab root while it's on screen and to
    /// the Properties page while that is, so what opens always opens over what the person sees.
    func libraryPresentations(model: LibraryViewModel, nav: LibraryNav, active: Bool) -> some View {
        modifier(LibraryPresentations(model: model, nav: nav, active: active))
    }
}

private struct LibraryPresentations: ViewModifier {
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    let active: Bool
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    func body(content: Content) -> some View {
        content
            .sheet(item: sheetBinding, onDismiss: { if active { nav.sheetDismissed() } }) { sheet in
                Group {
                    if let detents = detents(sheet) {
                        sheetContent(sheet).presentationDetents(detents)
                    } else {
                        sheetContent(sheet)
                    }
                }
                .presentationDragIndicator(.visible)
                .presentationBackground(HydraColors.background)
            }
            .alert(alertTitle, isPresented: alertShown, presenting: alertBinding.wrappedValue) { alert in
                alertActions(alert)
            } message: { alert in
                Text(alertMessage(alert))
            }
    }

    private var sheetBinding: Binding<LibrarySheet?> {
        Binding(get: { active ? nav.sheet : nil }, set: { if active { nav.sheet = $0 } })
    }

    private var alertBinding: Binding<LibraryAlert?> {
        Binding(get: { active ? nav.alert : nil }, set: { if active { nav.alert = $0 } })
    }

    private var alertShown: Binding<Bool> {
        Binding(get: { alertBinding.wrappedValue != nil }, set: { if !$0 { alertBinding.wrappedValue = nil } })
    }

    private var dismiss: SheetDismiss {
        { [nav] then in nav.closeSheet(then: then) }
    }

    private func detents(_ sheet: LibrarySheet) -> Set<PresentationDetent>? {
        switch sheet {
        case .sortFilter, .gameActions, .gameCollection, .collectionOptions: nil
        case .reorderCollection: [.large]
        default: [.medium, .large]
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: LibrarySheet) -> some View {
        let state = model.uiState
        switch sheet {
        case let .gameActions(gameId):
            if let game = model.gameFor(gameId) {
                GameActionsSheet(
                    game: game,
                    collections: state.collections,
                    dismiss: dismiss,
                    onOpenGame: { navigate(.game(gameId: gameId)) },
                    onCollection: { nav.sheet = .gameCollection(gameId) },
                    onTogglePin: { model.togglePin(gameId) },
                    onToggleHiddenFromOthers: { model.toggleHiddenFromOthers(gameId) },
                    onMoveToHidden: { model.moveToHiddenGames(gameId) },
                    onProperties: { nav.properties = gameId },
                    onRemove: { nav.alert = .removeGame(gameId) }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .gameCollection(gameId):
            if let game = model.gameFor(gameId) {
                GameCollectionSheet(
                    game: game,
                    collections: state.collections,
                    dismiss: dismiss,
                    onToggleFavorite: { model.toggleFavorite(gameId) },
                    onToggleCollection: { model.toggleCollection(gameId: gameId, collectionId: $0) },
                    onCreate: { nav.sheet = .createCollection(addGameId: gameId) }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case .sortFilter:
            SortFilterSheet(
                state: state,
                model: model,
                dismiss: dismiss,
                onCollectionOptions: { nav.sheet = .collectionOptions($0.id) },
                onCreateCollection: { nav.sheet = .createCollection(addGameId: nil) },
                onHiddenGames: { navigate(.hiddenGames) },
                onReorder: {
                    if let id = state.collectionFilter.customID { nav.sheet = .reorderCollection(id) }
                }
            )
        case let .collectionOptions(collectionId):
            if let collection = state.collections.first(where: { $0.id == collectionId }) {
                CollectionOptionsSheet(
                    collection: collection,
                    gameCount: state.allGames.filter { $0.collectionIds.contains(collection.id) }.count,
                    hasCustomOrder: state.allGames.contains { $0.collectionPositions[collection.id] != nil },
                    dismiss: dismiss,
                    onRename: { nav.sheet = .renameCollection(collection.id) },
                    onReorder: { nav.sheet = .reorderCollection(collection.id) },
                    onResetOrder: { nav.alert = .resetCollectionOrder(collection.id) },
                    onDelete: { nav.alert = .deleteCollection(collection.id) }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .reorderCollection(collectionId):
            if let collection = state.collections.first(where: { $0.id == collectionId }) {
                let order = areInOrder(.custom, collection: .custom(id: collection.id, name: collection.name))
                CollectionOrderSheet(
                    collectionName: collection.name,
                    games: state.allGames.filter { $0.collectionIds.contains(collection.id) }.sorted(by: order),
                    onSave: { ids in
                        nav.sheet = nil
                        model.saveCollectionOrder(collectionId: collection.id, gameIds: ids)
                    },
                    onCancel: { nav.sheet = nil }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .createCollection(addGameId):
            CollectionNameDialog(
                title: String(localized: "Create collection", bundle: #bundle),
                description: String(localized: "Create a new collection to organize your games", bundle: #bundle),
                confirmLabel: String(localized: "Create", bundle: #bundle),
                busyLabel: String(localized: "Creating…", bundle: #bundle),
                takenNames: state.collections.map(\.name),
                onSubmit: { await model.createCollection(name: $0, addGameId: addGameId) },
                onDismiss: { nav.sheet = nil }
            )
        case let .renameCollection(collectionId):
            if let collection = state.collections.first(where: { $0.id == collectionId }) {
                CollectionNameDialog(
                    title: String(localized: "Rename collection", bundle: #bundle),
                    description: String(localized: "Choose a new name for this collection.", bundle: #bundle),
                    confirmLabel: String(localized: "Rename collection", bundle: #bundle),
                    busyLabel: String(localized: "Renaming…", bundle: #bundle),
                    takenNames: state.collections.filter { $0.id != collection.id }.map(\.name),
                    onSubmit: { await model.renameCollection(collectionId: collection.id, name: $0) },
                    onDismiss: { nav.sheet = nil },
                    initialName: collection.name
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .resetAchievements(gameId):
            if let game = model.gameFor(gameId) {
                ResetAchievementsDialog(game: game, onConfirm: {
                    nav.sheet = nil
                    model.resetAchievements(gameId)
                }, onDismiss: { nav.sheet = nil })
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .updatePlaytime(gameId):
            if let game = model.gameFor(gameId) {
                UpdatePlaytimeDialog(game: game, onSubmit: { minutes in
                    nav.sheet = nil
                    model.updatePlaytime(gameId: gameId, hydraMinutes: minutes)
                }, onDismiss: { nav.sheet = nil })
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .resetPlaytime(gameId):
            if let game = model.gameFor(gameId) {
                ResetPlaytimeDialog(game: game, onConfirm: {
                    nav.sheet = nil
                    model.resetPlaytime(gameId)
                }, onDismiss: { nav.sheet = nil })
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        }
    }

    // MARK: Alerts

    private var alertTitle: String {
        switch alertBinding.wrappedValue {
        case .removeGame: String(localized: "Are you sure?", bundle: #bundle)
        case .deleteCollection: String(localized: "Delete collection?", bundle: #bundle)
        case .resetCollectionOrder: String(localized: "Reset custom order?", bundle: #bundle)
        case nil: ""
        }
    }

    private func alertMessage(_ alert: LibraryAlert) -> String {
        switch alert {
        case let .removeGame(id):
            let title = model.gameFor(id)?.game.title ?? String(localized: "this game", bundle: #bundle)
            return String(localized: "This will remove \(title) from your library", bundle: #bundle)
        case let .deleteCollection(id):
            return String(localized: "Are you sure you want to delete “\(collectionName(id))”? Games will stay in your library and will only be removed from this collection.", bundle: #bundle)
        case .resetCollectionOrder: return String(localized: "Your games will go back to alphabetical order. This can't be undone.", bundle: #bundle)
        }
    }

    private func collectionName(_ id: String) -> String {
        model.uiState.collections.first { $0.id == id }?.name ?? ""
    }

    @ViewBuilder
    private func alertActions(_ alert: LibraryAlert) -> some View {
        switch alert {
        case let .removeGame(id):
            Button(String(localized: "Remove", bundle: #bundle), role: .destructive) { removeWithUndo(id, model: model, nav: nav, toast: toast) }
        case let .deleteCollection(id):
            Button(String(localized: "Delete collection", bundle: #bundle), role: .destructive) { model.deleteCollection(id) }
        case let .resetCollectionOrder(id):
            Button(String(localized: "Reset", bundle: #bundle), role: .destructive) { model.resetCollectionOrder(id) }
        }
        Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
    }
}

/// Android's `removeWithUndo`: closes Properties, hides the game at once and offers Undo; the
/// view model removes it for real once the toast has gone.
@MainActor func removeWithUndo(_ gameId: String, model: LibraryViewModel, nav: LibraryNav, toast: ToastAction) {
    nav.properties = nil
    model.requestRemove(gameId)
    toast(Toast(String(localized: "Game removed from library", bundle: #bundle), action: .init(String(localized: "Undo", bundle: #bundle)) { model.undoRemove(gameId) }))
}

// MARK: - Content

struct LibraryContent: View {
    let model: LibraryViewModel
    let nav: LibraryNav
    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast
    @State private var searchPresented = false
    @State private var gridWidth: CGFloat = 390
    @State private var position = ScrollPosition(edge: .top)

    private var state: LibraryUiState { model.uiState }
    private var ready: Bool { account.signedIn && !state.isLoading }

    var body: some View {
        Group {
            if !account.signedIn {
                SignInPrompt(icon: .library, title: String(localized: "Sign in to see your library", bundle: #bundle), message: String(localized: "Your games, favorites and collections from Hydra show up here.", bundle: #bundle))
            } else if state.isLoading {
                ProgressView().tint(HydraColors.body).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(String(localized: "Loading", bundle: #bundle))
            } else {
                VStack(spacing: 0) {
                    categoryTabs
                    grid
                }
            }
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Library", bundle: #bundle))
        .navigationSubtitle(ready ? subtitle : "")
        .toolbar {
            // Android's order: Search, Sort & filter, then the avatar, which sits apart.
            if ready {
                DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    SortFilterAction(active: state.sheetFiltersActive) { nav.sheet = .sortFilter }
                }
            }
            if account.signedIn, let me = state.me {
                MyAvatarToolbarItem(me)
            }
        }
        .modifier(LibrarySearchable(model: model, enabled: ready, presented: $searchPresented))
        #if DEBUG
        .task {
            await LibraryDebug.open(model: model, nav: nav, search: { query in
                model.onQueryChange(query)
                searchPresented = true
            }, toast: toast)
        }
        #endif
    }

    private var subtitle: String {
        let count = state.games.count
        return "\(String(localized: "\(count) games", bundle: #bundle)) · \(state.sort.label)"
    }

    // MARK: Tabs

    private var categoryTabs: some View {
        HydraTabRow(
            tabs: LibraryCategory.allCases.map { HydraTab($0.label) },
            selectedIndex: LibraryCategory.allCases.firstIndex(of: state.category) ?? 0,
            scrollable: gridWidth >= AdaptiveLayout.wideLayoutMinWidth
        ) { model.onCategorySelect(LibraryCategory.allCases[$0]) }
    }

    // MARK: Grid

    private var grid: some View {
        let mode = state.viewMode
        let gap: CGFloat = mode == .compact ? 10 : 12
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: libraryColumns(mode, width: gridWidth))
        return ScrollView {
            if state.games.isEmpty {
                LibraryEmptyState(state: state, onClearFilters: model.clearFilters)
            } else {
                LazyVGrid(columns: columns, spacing: gap) {
                    // Android animates placement only (no fade in or out): cards slide to their new
                    // slots, and one that leaves or arrives does so at once.
                    ForEach(state.games, id: \.game.id) { entry in card(entry, mode: mode).transition(.identity) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 24)
                .animation(HydraMotion.standard, value: state.games.map(\.game.id))
            }
        }
        .scrollPosition($position)
        .scrollToTopOnTabReselect($position)
        .onChange(of: state.category) { position.scrollTo(edge: .top) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
        .refreshable { await model.sync() }
    }

    @ViewBuilder
    private func card(_ entry: LibraryGame, mode: LibraryViewMode) -> some View {
        let open: @MainActor @Sendable () -> Void = { [navigate] in navigate(.game(gameId: entry.game.id)) }
        let actions: @MainActor @Sendable () -> Void = { [nav] in nav.sheet = .gameActions(entry.game.id) }
        Group {
            if mode == .large {
                LibraryGameLargeCard(entry: entry, onClick: open, onLongClick: actions, height: gridWidth >= 900 ? 300 : 188)
            } else {
                LibraryGameCard(entry: entry, onClick: open, onLongClick: actions)
            }
        }
        // VoiceOver can't pull to refresh, so each card offers the sync as an action too.
        .accessibilityAction(named: Text("Sync library", bundle: #bundle)) { Task { await model.sync() } }
    }
}

/// The desktop's empty states: no games, no favorites, an empty collection, or nothing matching.
struct LibraryEmptyState: View {
    let state: LibraryUiState
    let onClearFilters: () -> Void

    var body: some View {
        let (icon, title, message) = content
        EmptyState(icon: icon, title: title, message: message) {
            if icon == .search && state.hasActiveFilters {
                Button(String(localized: "Clear filters", bundle: #bundle), action: onClearFilters).hydraButton(.outline, size: .regular)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 48)
    }

    private var content: (HydraIcon, String, String) {
        let filter = state.collectionFilter
        if state.allGames.isEmpty {
            return (.library, String(localized: "Your library is empty", bundle: #bundle), String(localized: "Add games from the catalogue to get started", bundle: #bundle))
        }
        if filter == .favorites, !state.allGames.contains(where: \.isFavorite) {
            return (.heart, String(localized: "No favorite games", bundle: #bundle), String(localized: "Mark games as favorites to keep them handy here.", bundle: #bundle))
        }
        if let id = filter.customID, !state.allGames.contains(where: { $0.collectionIds.contains(id) }) {
            return (.folder, String(localized: "This collection is empty", bundle: #bundle), String(localized: "Long-press any game, open Collection, and add it here.", bundle: #bundle))
        }
        return (.search, String(localized: "No results found", bundle: #bundle), String(localized: "Try a different search or adjust your filters.", bundle: #bundle))
    }
}

// MARK: - Search

/// The desktop's library search: fuzzy title match, up to 3 recent searches and, from 2
/// characters, up to 3 of your games as suggestions. `.searchable` draws the field (it folds into
/// a toolbar button until opened, like Android's top bar search) and Cancel clears the query.
private struct LibrarySearchable: ViewModifier {
    let model: LibraryViewModel
    let enabled: Bool
    @Binding var presented: Bool
    @Environment(\.navigate) private var navigate
    @FocusState private var focused: Bool
    /// Android's dropdown shows only while the field has focus: a pick or a submit drops the
    /// keyboard and gives the screen to the results, and typing or focusing brings it back. The
    /// suggestions list follows this flag, since it stays up for as long as search is open.
    @State private var showsSuggestions = true

    func body(content: Content) -> some View {
        if enabled {
            content
                .searchable(text: query, isPresented: $presented, placement: .toolbar, prompt: String(localized: "Search library", bundle: #bundle))
                .searchToolbarBehavior(.minimize)
                .searchFocused($focused)
                .searchSuggestions { if showsSuggestions { suggestions } }
                .onSubmit(of: .search) { submit(model.uiState.query) }
                .onChange(of: focused) { _, now in if now { showsSuggestions = true } }
                .onChange(of: presented) { _, now in if now { showsSuggestions = true } }
                #if DEBUG
                .task {
                    // `searchSubmitted`: the suggestions, then a pick of the recent "elden".
                    guard LibraryDebug.state == "searchSubmitted" else { return }
                    try? await Task.sleep(for: .milliseconds(2_000))
                    submit("elden")
                }
                #endif
        } else {
            content
        }
    }

    private var query: Binding<String> {
        Binding(get: { model.uiState.query }, set: { text in
            // The field writes its text back when focus moves; only a real edit reopens the list.
            guard text != model.uiState.query else { return }
            showsSuggestions = true
            model.onQueryChange(text)
        })
    }

    /// Android's `submit`: search for `text`, remember it, and drop the keyboard so the
    /// suggestions give way to the results.
    private func submit(_ text: String) {
        showsSuggestions = false
        focused = false
        model.onQueryChange(text)
        Task { await model.rememberSearch(text) }
    }

    @ViewBuilder
    private var suggestions: some View {
        let state = model.uiState
        let trimmed = state.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let recents = state.recentSearches
            .filter { trimmed.isEmpty || $0.localizedCaseInsensitiveContains(trimmed) }
            .prefix(3)
        let games = trimmed.count >= 2
            ? Array(state.allGames.filter { fuzzyMatches($0.game.title, trimmed) }.sorted(by: areInOrder(state.sort)).prefix(3))
            : []
        if !recents.isEmpty {
            Section {
                ForEach(Array(recents), id: \.self) { recent in
                    HStack {
                        Button { submit(recent) } label: {
                            Label(recent, hydraIcon: .history).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button { Task { await model.forgetSearch(recent) } } label: {
                            Label(String(localized: "Remove from history", bundle: #bundle), hydraIcon: .close).labelStyle(.iconOnly)
                        }
                        .foregroundStyle(HydraColors.placeholder)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                HStack {
                    Text("Recent searches", bundle: #bundle)
                    Spacer()
                    Button(String(localized: "Clear", bundle: #bundle)) { Task { await model.clearSearchHistory() } }
                }
            }
        }
        if !games.isEmpty {
            Section(String(localized: "Suggestions", bundle: #bundle)) {
                ForEach(games, id: \.game.id) { entry in
                    Button {
                        submit(state.query)
                        navigate(.game(gameId: entry.game.id))
                    } label: {
                        HStack(spacing: 12) {
                            GameCover(url: entry.game.coverUrl, width: 26, cornerRadius: 3)
                            Text(entry.game.title).font(HydraFont.body.weight(.medium)).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Previews

extension HydraIcon {
    /// The SF Symbol for icons that have one (custom glyphs use `HydraIconImage`).
    var symbol: String { systemName ?? "circle" }
}

private struct LibraryPreviewHost: View {
    var dependencies = HydraDependencies.fake()
    var library: (any LibraryRepository)?
    var signedIn = true

    var body: some View {
        NavigationStack { LibraryScreen(dependencies: dependencies, library: library ?? dependencies.library) }
            .environment(\.account, AccountAccess(signedIn: signedIn, requestSignIn: {}))
            .tint(HydraColors.muted)
            .preferredColorScheme(.dark)
    }
}

#Preview("Loaded") {
    LibraryPreviewHost()
}

#Preview("Signed out") {
    LibraryPreviewHost(dependencies: .fake(signedIn: false), signedIn: false)
}

#Preview("Empty library") {
    LibraryPreviewHost(library: FakeLibraryRepository(games: [], collections: []))
}
