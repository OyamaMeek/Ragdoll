import Foundation
import Testing
import RagdollCore
@testable import Ragdoll

@Test @MainActor func scheduledCodexProjectsFollowTheirMostRecentlyUpdatedSession() throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let store = try Store(path: root.appendingPathComponent("index.sqlite").path)
    var old = Session(id: "codex:old", nativeID: UUID().uuidString, source: "codex", title: "较早会话", project: "/a-old", home: CodexScheduledMessage.desktopHome.path, created: 1, updated: 100)
    let recent = Session(id: "codex:recent", nativeID: UUID().uuidString, source: "codex", title: "最近会话", project: "/z-recent", home: CodexScheduledMessage.desktopHome.path, created: 1, updated: 300)
    let duplicate = Session(id: "codex:duplicate", nativeID: UUID().uuidString, source: "codex", title: "同项目会话", project: "/a-old", home: CodexScheduledMessage.desktopHome.path, created: 1, updated: 200)
    for session in [old, recent, duplicate] { _ = try store.save(session) }
    let model = AppModel(root: root)
    #expect(model.codexMessageProjects == ["/z-recent", "/a-old"])
    old.updated = 400
    _ = try store.save(old)
    try model.reload()
    #expect(model.codexMessageProjects == ["/a-old", "/z-recent"])
}

@Test @MainActor func scheduledCodexMessageLoadsCancelsAndKeepsSessionChoicesIndependentOfSearch() throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let store = try Store(path: root.appendingPathComponent("index.sqlite").path)
    let session = Session(id: "codex:scheduled", nativeID: "019ab102-1234-7123-8123-123456789abc", source: "codex", title: "目标会话", project: "/project", home: CodexScheduledMessage.desktopHome.path)
    _ = try store.save(session)
    let reset = Date().addingTimeInterval(600).timeIntervalSince1970
    let account = try JSONDecoder().decode(CodexAccount.self, from: JSONSerialization.data(withJSONObject: ["id": "a", "label": "A", "email": "", "planType": "plus", "isCurrent": true, "fiveHour": ["usedPercent": 20, "resetAt": reset]]))
    try CodexScheduledMessage.configure(root: root, account: account, session: session, text: "继续原会话")
    let model = AppModel(root: root)
    #expect(model.codexMessageStates["a"]?.target.nativeID == session.nativeID)
    model.query = "没有匹配的会话"
    try model.reload()
    #expect(model.sessions.isEmpty)
    #expect(model.codexMessageSessions.map(\.id) == [session.id])
    model.cancelCodexMessage("a")
    #expect(model.codexMessageStates["a"]?.enabled == false)
    #expect(try CodexScheduledMessage.load(root: root)["a"]?.enabled == false)
    model.scheduleCodexMessage("missing", sessionID: session.id, text: "继续")
    #expect(model.codexAccountsError != nil)
    #expect(try CodexScheduledMessage.load(root: root).count == 1)
}

@Test @MainActor func codexAutoActivationTogglePersistsWithoutChangingSessionsOrStartingInference() throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    try CodexAutoActivation.configure(root: root, id: "a", enabled: false)
    let model = AppModel(root: root)
    model.setCodexAutoActivation("a", enabled: true)
    #expect(try CodexAutoActivation.load(root: root)["a"]?.enabled == true)
    #expect(model.codexAutoStates["a"]?.lastAttempt == nil)
    model.setCodexAutoActivation("a", enabled: false)
    #expect(model.codexAutoStates["a"]?.nextCheck == nil)
    #expect(model.sessions.isEmpty)
    #expect(model.settings.locations.isEmpty)
}

@Test func antigravitySourceDisplayAndSettingsUpgradePreserveIsolatedLocations() {
    #expect(sourceName("antigravity") == "Antigravity")
    let defaults = [
        Location(source: "codex", path: "/u/.codex"),
        Location(source: "claude", path: "/u/.claude"),
        Location(source: "dsh", path: "/u/.dsh"),
        Location(source: "antigravity", path: "/u/.gemini")
    ]
    var empty = Settings()
    let emptyChanged = empty.applyDefaultLocations(defaults)
    #expect(emptyChanged)
    #expect(empty.locations == defaults)

    var legacy = Settings()
    legacy.locations = Array(defaults.prefix(3))
    let legacyChanged = legacy.applyDefaultLocations(defaults)
    let legacyRepeated = legacy.applyDefaultLocations(defaults)
    #expect(legacyChanged)
    #expect(legacy.locations.map(\.source) == ["codex", "claude", "dsh", "antigravity"])
    #expect(!legacyRepeated)

    var isolated = Settings()
    isolated.locations = [Location(source: "codex", path: "/isolated/codex")]
    let isolatedChanged = isolated.applyDefaultLocations(defaults)
    #expect(!isolatedChanged)
    #expect(isolated.locations == [Location(source: "codex", path: "/isolated/codex")])
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["RAGDOLL_CODEX_ACCOUNTS_LIVE"] == "1"))
@MainActor func realCodexAccountsLoadThroughTheAppModelWithoutChangingUsage() async throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let model = AppModel(root: root)
    await model.manageCodexAccounts("list")
    #expect(model.codexAccountsError == nil)
    #expect(!model.codexAccounts.isEmpty)
    #expect(model.codexAccounts.filter(\.isCurrent).count <= 1)
    #expect(!model.codexAccountsBusy)
    #expect(model.sessions.isEmpty)
    #expect(model.settings.locations.isEmpty)
    await model.bridge.close()
}

@Test @MainActor func codexAccountPageAndActionsPreserveUsageAndReleaseBusyState() async throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let model = AppModel(root: root)
    #expect(Page.allCases.contains(.accounts))
    await model.manageCodexAccounts("switch")
    #expect(!model.codexAccountsBusy)
    #expect(!model.codexLoginInProgress)
    #expect(model.codexAccounts.isEmpty)
    #expect(model.codexAccountsError?.contains("账号") == true)
    #expect(model.codexAccountsError?.contains("Codex Tools") != true)
    await model.manageCodexAccounts("remove")
    #expect(!model.codexAccountsBusy)
    #expect(model.codexAccountsError?.contains("账号") == true)
    #expect(model.sessions.isEmpty)
    #expect(model.settings.locations.isEmpty)
    await model.bridge.close()
}

@Test func codexAccountViewModelPreservesMissingQuotaAndCurrentIdentity() throws {
    let data = Data(#"{"id":"a","label":"Work","email":"work@example.com","planType":"plus","isCurrent":true,"fiveHour":{"usedPercent":12,"resetAt":2000000000},"oneWeek":null,"fetchedAt":100,"usageError":null}"#.utf8)
    let account = try JSONDecoder().decode(CodexAccount.self, from: data)
    #expect(account.displayName == "work@example.com")
    #expect(account.isCurrent)
    #expect(account.fiveHour?.usedPercent == 12)
    #expect(account.oneWeek == nil)
    let responseData = Data(#"{"accounts":[],"authUrl":"https://auth.openai.com/oauth/authorize?state=abc","status":"started","message":null}"#.utf8)
    let response = try JSONDecoder().decode(CodexAccountsResponse.self, from: responseData)
    #expect(response.authUrl == "https://auth.openai.com/oauth/authorize?state=abc")
}

@Test @MainActor func codexWarmupUsesRuntimeAndReleasesBusyStateAfterFailure() async throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let model = AppModel(root: root)
    let home = root.appendingPathComponent("missing-codex").path
    model.settings.locations = [Location(source: "codex", path: home)]
    await model.warmupCodex(home)
    #expect(model.codexWarmupResults.isEmpty)
    try await model.bridge.start(dataDirectory: root)
    model.ready = true
    await model.warmupCodex(home)
    #expect(model.warmingCodexHome == nil)
    #expect(model.codexWarmupResults[home]?.contains("登录") == true)
    #expect(!FileManager.default.fileExists(atPath: home))
    #expect(model.sessions.isEmpty)
    await model.bridge.close()
}

@Test @MainActor func configuredRepositoryShowsCachedInterfaceDuringLoadingAndAfterFailure() async throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try Store(path: root.appendingPathComponent("index.sqlite").path)
    var settings = Settings(); settings.archivePath = root.appendingPathComponent("missing-repo").path
    try store.saveSettings(settings)
    let cached = Session(id: "cached", source: "codex", title: "Cached history")
    try store.save(cached)
    let model = AppModel(root: root)
    #expect(!model.needsArchiveSetup)
    #expect(model.sessions.map(\.id) == ["cached"])
    model.loadingArchive = true
    #expect(!model.needsArchiveSetup)
    model.loadingArchive = false
    await model.launch()
    #expect(!model.needsArchiveSetup)
    #expect(model.sessions.map(\.id) == ["cached"])
    #expect(!model.ready)
    #expect(!model.archiveLoaded)
    #expect(model.error != nil)
    await model.refresh(); await model.archiveNow()
    #expect(!FileManager.default.fileExists(atPath: settings.archivePath))
    await model.bridge.close()
}

@Test @MainActor func firstLaunchRequiresRepositoryBeforeScanningOrImporting() async throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let model = AppModel(root: root)
    await model.launch()
    #expect(model.needsArchiveSetup)
    #expect(!model.ready)
    #expect(!model.scanning)
    #expect(model.settings.locations.isEmpty)
    #expect(model.sessions.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("conversations").path))
    await model.refresh()
    #expect(!model.scanning)
    await model.bridge.close()
}

@Test @MainActor func startupRestoresRepositoryBeforeScanningAndFailsClosed() async throws {
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".agent/tests/\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let repo = root.appendingPathComponent("repo")
    try Archive.prepare(repo)
    let config = Process(); config.executableURL = URL(fileURLWithPath: "/usr/bin/git"); config.arguments = ["-C", repo.path, "config", "user.name", "Startup"]
    try config.run(); config.waitUntilExit()
    let email = Process(); email.executableURL = URL(fileURLWithPath: "/usr/bin/git"); email.arguments = ["-C", repo.path, "config", "user.email", "startup@localhost"]; try email.run(); email.waitUntilExit()
    let archived = Session(id: "only-in-git", source: "codex", title: "Git history", usage: [Usage(time: 1, model: "model", input: 17, output: 29)])
    _ = try Archive.save([archived], to: repo)
    let model = AppModel(root: root)
    model.settings.locations = [Location(source: "codex", path: root.appendingPathComponent("empty-source").path)]
    model.persistSettings()
    await model.launch()
    #expect(model.needsArchiveSetup)
    await model.configureArchive(repo)
    #expect(model.ready)
    #expect(!model.needsArchiveSetup)
    #expect(model.sessions.map(\.id) == ["only-in-git"])
    model.select("only-in-git")
    #expect(model.selectedID == archived.id)
    #expect(model.sessions.first?.tokens == 46)
    await model.archiveNow()
    #expect(!model.archiving)
    await model.bridge.close()
    try Data("broken".utf8).write(to: repo.appendingPathComponent(".ragdoll-usage-manifest.json"))
    let failed = AppModel(root: root)
    await failed.launch()
    #expect(!failed.ready)
    #expect(!failed.needsArchiveSetup)
    #expect(failed.error != nil)
    await failed.refresh(); await failed.archiveNow()
    #expect(try String(contentsOf: repo.appendingPathComponent(".ragdoll-usage-manifest.json"), encoding: .utf8) == "broken")
    await failed.bridge.close()
}
