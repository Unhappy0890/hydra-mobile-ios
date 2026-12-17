import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

@Suite struct NetworkSettingsRepositoryTests {
    private let table = RouteTable()
    private let offline = testOfflineStore()

    private static let me = """
    {"id":"Me000001","displayName":"Night Owl","username":"owl","email":"  ","profileVisibility":"FRIENDS",
     "souvenirsVisibility":"PUBLIC","screenshotsVisibility":"PRIVATE","screenshotCommentsPolicy":"NOBODY","allowCloudGifts":false,
     "subscription":{"expiresAt":"2999-01-01T23:59:59.999Z","status":"active","plan":{"type":"Cloud"}}}
    """

    private func make(flags: [String] = []) async throws -> (NetworkSettingsRepository, AccountRepository) {
        table["GET /profile/me"] = .json(Self.me)
        table["PATCH /profile"] = .empty
        table["GET /features"] = .json("[" + flags.map { "\"\($0)\"" }.joined(separator: ",") + "]")
        let session = TestSession(signedIn: true)
        let account = AccountRepository(api: table.api, session: session, offline: offline.store, network: TestNetwork())
        let featureFlags = FeatureFlags(api: table.api, session: session, network: TestNetwork(), store: InMemoryKeyValueStore())
        _ = try await eventually { account.currentMe }
        try await waitUntil { featureFlags.currentEnabled == Set(flags) && table.sent("GET", "/features").count >= 1 }
        return (NetworkSettingsRepository(api: table.api, account: account, featureFlags: featureFlags, appVersion: "1.2.3"), account)
    }

    @Test func settingsComeFromTheAccountBehindFeatureFlags() async throws {
        let (settings, _) = try await make()
        let plain = try await firstValue(of: settings.settings()) { $0.username != nil }
        #expect(plain.profileVisibility == .friendsOnly)
        #expect(plain.appVersion == "1.2.3")
        #expect(plain.cloud?.active == true)
        #expect(plain.souvenirsVisibility == .public)
        #expect(plain.screenshotsVisibility == nil)
        #expect(plain.screenshotCommentsPolicy == nil)
        #expect(plain.allowCloudGifts == false)
        #expect(plain.username == "owl")
        // A blank email is no email.
        #expect(plain.email == nil)
    }

    @Test func screenshotSettingsNeedTheirFlags() async throws {
        let (withShots, _) = try await make(flags: [FeatureFlags.screenshots])
        let onlyShots = try await firstValue(of: withShots.settings()) { $0.username != nil }
        #expect(onlyShots.screenshotsVisibility == .private)
        #expect(onlyShots.screenshotCommentsPolicy == nil)

        let table2 = RouteTable()
        table2["GET /profile/me"] = .json(Self.me)
        table2["GET /features"] = .json(#"["SCREENSHOTS","SCREENSHOT_COMMENTS"]"#)
        let session = TestSession(signedIn: true)
        let account = AccountRepository(api: table2.api, session: session, offline: testOfflineStore().store, network: TestNetwork())
        let flags = FeatureFlags(api: table2.api, session: session, network: TestNetwork(), store: InMemoryKeyValueStore())
        let both = NetworkSettingsRepository(api: table2.api, account: account, featureFlags: flags, appVersion: "")
        let all = try await firstValue(of: both.settings()) { $0.screenshotCommentsPolicy != nil }
        #expect(all.screenshotCommentsPolicy == .nobody)
    }

    @Test func editsShowAtOnceAndAreKeptWhenSaved() async throws {
        let (settings, account) = try await make()

        #expect(try await settings.setProfileVisibility(visibility: .private))
        #expect(account.currentMe?.profileVisibility == "PRIVATE")
        #expect(table.sent("PATCH", "/profile").last { $0.json["profileVisibility"] != nil }?.json["profileVisibility"] as? String == "PRIVATE")
        #expect(try await settings.setSouvenirsVisibility(visibility: .friendsOnly))
        #expect(account.currentMe?.souvenirsVisibility == "FRIENDS")
        #expect(try await settings.setScreenshotsVisibility(visibility: .public))
        #expect(account.currentMe?.screenshotsVisibility == "PUBLIC")
        #expect(try await settings.setScreenshotCommentsPolicy(policy: .everyone))
        #expect(account.currentMe?.screenshotCommentsPolicy == "EVERYONE")
        #expect(try await settings.setAllowCloudGifts(allow: true))
        #expect(account.currentMe?.allowCloudGifts == true)
        #expect(table.sent("PATCH", "/profile").last { $0.json["allowCloudGifts"] != nil }?.json["allowCloudGifts"] as? Bool == true)
    }

    @Test func refusedEditsAreRolledBack() async throws {
        let (settings, account) = try await make()
        table["PATCH /profile"] = .json("{}", code: 500)

        #expect(try await settings.setProfileVisibility(visibility: .private) == false)
        #expect(account.currentMe?.profileVisibility == "FRIENDS")
        #expect(try await settings.setSouvenirsVisibility(visibility: .private) == false)
        #expect(account.currentMe?.souvenirsVisibility == "PUBLIC")
        #expect(try await settings.setScreenshotsVisibility(visibility: .public) == false)
        #expect(account.currentMe?.screenshotsVisibility == "PRIVATE")
        #expect(try await settings.setScreenshotCommentsPolicy(policy: .friends) == false)
        #expect(account.currentMe?.screenshotCommentsPolicy == "NOBODY")
        #expect(try await settings.setAllowCloudGifts(allow: true) == false)
        #expect(account.currentMe?.allowCloudGifts == false)
    }

    @Test func signedOutEditsNeverReachTheApi() async throws {
        let account = AccountRepository(api: table.api, session: TestSession(signedIn: false), offline: offline.store, network: TestNetwork())
        let flags = FeatureFlags(api: table.api, session: TestSession(signedIn: false), network: TestNetwork(), store: InMemoryKeyValueStore())
        let settings = NetworkSettingsRepository(api: table.api, account: account, featureFlags: flags, appVersion: "")

        #expect(try await settings.setProfileVisibility(visibility: .private) == false)
        #expect(try await settings.setAllowCloudGifts(allow: true) == false)
        #expect(table.sent("PATCH", "/profile").isEmpty)
        let signedOut = try await firstValue(of: settings.settings()) { _ in true }
        #expect(signedOut.profileVisibility == .public)
        #expect(signedOut.allowCloudGifts)
    }

    @Test func refreshAccountReloadsIt() async throws {
        let (settings, account) = try await make()
        table["GET /profile/me"] = .json(Self.me.replacingOccurrences(of: "Night Owl", with: "Day Owl"))

        try await settings.refreshAccount()

        #expect(account.currentMe?.displayName == "Day Owl")
    }

    @Test func blockedUsersListEveryPageNewestFirst() async throws {
        let (settings, _) = try await make()
        table.on("GET /profile/blocks") { request in
            request.query("skip") == "0"
                ? .json(#"{"totalBlocks":3,"blocks":[{"id":"a","displayName":"A","createdAt":"2026-01-01T00:00:00.000Z"},{"id":"b","displayName":"B","createdAt":"2026-03-01T00:00:00.000Z"}]}"#)
                : .json(#"{"totalBlocks":3,"blocks":[{"id":"c","displayName":"C"}]}"#)
        }

        let blocked = try await settings.blockedUsers()

        #expect(blocked.map(\.user.id) == ["b", "a", "c"])
        #expect(blocked.last?.blockedAt == 0)
        #expect(table.sent("GET", "/profile/blocks").map { $0.query("take") } == ["100", "100"])
    }

    @Test func unblockingSaysWhetherItWorked() async throws {
        let (settings, _) = try await make()
        table["POST /users/a/unblock"] = .empty

        #expect(try await settings.unblock(userId: "a"))
        #expect(try await settings.unblock(userId: "z") == false)
    }
}
