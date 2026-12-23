extension FriendsRepository {
    public func followDepartures(_ forget: @Sendable (String) async -> Void) async {
        var known: Set<String> = []
        for await list in friends() {
            let current = Set(list.map(\.user.id))
            for friendId in known.subtracting(current) { await forget(friendId) }
            known = current
        }
    }
}
