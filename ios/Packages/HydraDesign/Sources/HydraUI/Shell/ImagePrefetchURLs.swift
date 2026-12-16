import Foundation
import HydraData
import HydraDesign
import HydraModel

/// What Android's `ImagePrefetcher` downloads while on Wi-Fi, so your library's artwork and your
/// own pictures show offline even for games you haven't scrolled to yet.
public enum ImagePrefetchURLs {
    /// Your own avatar and banner first, then every cover before the larger heroes and logos;
    /// blank and repeated URLs dropped. Only your own profile carries a friend code; guests and the
    /// loading placeholder don't, so theirs are skipped.
    public static func urls(games: [LibraryGame], me: UserProfile, apiURL: URL) -> [String] {
        var own: [String?] = []
        if me.friendCode != nil {
            own = [me.user.avatarImageUrl(apiURL: apiURL), me.backgroundUrl]
        }
        let covers: [String?] = games.map(\.game.coverUrl)
        let artwork: [String?] = games.flatMap { [$0.game.heroUrl, $0.game.logoUrl] }
        return RemoteImagePrefetcher.order([own, covers, artwork])
    }

    /// The URL lists to prefetch as the library, your profile and the connection change: the
    /// lists above while online and unmetered, else an empty list (which stops a download in
    /// progress). Nothing until each source has a value, as Android's `combine`.
    public static func updates(dependencies: HydraDependencies) -> AsyncStream<[String]> {
        let library = dependencies.library
        let profile = dependencies.profile
        let network = dependencies.networkMonitor
        let apiURL = dependencies.environment.apiURL
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let inputs = Inputs(continuation: continuation, apiURL: apiURL)
            let task = Task {
                await withDiscardingTaskGroup { group in
                    group.addTask { for await games in library.games() { await inputs.set(games: games) } }
                    group.addTask { for await me in profile.me() { await inputs.set(me: me) } }
                    group.addTask { for await online in network.isOnline { await inputs.set(online: online) } }
                    group.addTask { for await unmetered in network.unmetered { await inputs.set(unmetered: unmetered) } }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private actor Inputs {
        private let continuation: AsyncStream<[String]>.Continuation
        private let apiURL: URL
        private var games: [LibraryGame]?
        private var me: UserProfile?
        private var online: Bool?
        private var unmetered: Bool?

        init(continuation: AsyncStream<[String]>.Continuation, apiURL: URL) {
            self.continuation = continuation
            self.apiURL = apiURL
        }

        func set(games: [LibraryGame]) { self.games = games; emit() }
        func set(me: UserProfile) { self.me = me; emit() }
        func set(online: Bool) { self.online = online; emit() }
        func set(unmetered: Bool) { self.unmetered = unmetered; emit() }

        private func emit() {
            guard let games, let me, let online, let unmetered else { return }
            continuation.yield(online && unmetered ? ImagePrefetchURLs.urls(games: games, me: me, apiURL: apiURL) : [])
        }
    }
}
