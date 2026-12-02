import Foundation

public struct Usage: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var time: Double
    public var model: String
    public var input: Int
    public var output: Int
    public var cacheRead: Int
    public var cacheWrite: Int
    public var tokens: Int { input + output + cacheRead + cacheWrite }
    public init(id: String = UUID().uuidString, time: Double, model: String, input: Int, output: Int, cacheRead: Int = 0, cacheWrite: Int = 0) {
        self.id = id; self.time = time; self.model = model; self.input = input; self.output = output; self.cacheRead = cacheRead; self.cacheWrite = cacheWrite
    }
}

public struct Session: Codable, Identifiable, Sendable, Equatable {
    public var id: String
    public var nativeID: String
    public var source: String
    public var title: String
    public var project: String
    public var home: String
    public var created: Double
    public var updated: Double
    public var parentID: String?
    public var provider: String?
    public var nativeSource: String?
    public var canonicalID: String?
    public var usage: [Usage]
    public var warnings: [String]
    public var tokens: Int { usage.reduce(0) { $0 + $1.tokens } }
    public var projectName: String { project.isEmpty ? "未关联项目" : URL(fileURLWithPath: project).lastPathComponent }
    public init(id: String, nativeID: String? = nil, source: String, title: String, project: String = "", home: String = "", created: Double = Date().timeIntervalSince1970 * 1000, updated: Double? = nil, usage: [Usage] = [], warnings: [String] = []) {
        self.id = id; self.nativeID = nativeID ?? id; self.source = source; self.title = title; self.project = project; self.home = home; self.created = created; self.updated = updated ?? created
        self.usage = usage; self.warnings = warnings
    }
}

public struct Location: Codable, Sendable, Equatable {
    public var source: String
    public var path: String
    public init(source: String, path: String) { self.source = source; self.path = path }
}

public struct Price: Codable, Sendable, Equatable {
    public var input: Double
    public var output: Double
    public var cacheRead: Double
    public var cacheWrite: Double
    public var reference: String
    public var date: String
    public init(input: Double, output: Double, cacheRead: Double = 0, cacheWrite: Double = 0, reference: String = "用户设置", date: String = "2026-11-16") {
        self.input = input; self.output = output; self.cacheRead = cacheRead; self.cacheWrite = cacheWrite; self.reference = reference; self.date = date
    }
    public func cost(_ usage: Usage) -> Double {
        (Double(usage.input) * input + Double(usage.output) * output + Double(usage.cacheRead) * cacheRead + Double(usage.cacheWrite) * cacheWrite) / 1_000_000
    }
}

public struct ArchiveRemote: Codable, Sendable, Equatable {
    public var remote: String
    public var branch: String
    public init(remote: String = "origin", branch: String = "main") { self.remote = remote; self.branch = branch }
}

public struct Settings: Codable, Sendable {
    public var locations: [Location] = []
    public var knownSources: [String]?
    public var archivePath = ""
    public var archiveRemote: ArchiveRemote?
    public var backgroundEnabled: Bool?
    public var excludedProjects: [String] = []
    public var weeklyBudget: Double?
    public var showWeeklyBudget: Bool?
    public var prices: [String: Price] = [
        "gpt-6.1-sol": Price(input: 2, output: 10, cacheRead: 0.1, cacheWrite: 2.5, reference: "https://developers.openai.com/api/docs/pricing"),
        "gpt-6.1-terra": Price(input: 1, output: 5, cacheRead: 0.05, cacheWrite: 1.25, reference: "https://developers.openai.com/api/docs/pricing"),
        "gpt-6-astra": Price(input: 10, output: 50, cacheRead: 1, cacheWrite: 12.5, reference: "https://developers.openai.com/api/docs/pricing"),
        "gpt-6-luna": Price(input: 0.1, output: 0.5, cacheRead: 0.01, cacheWrite: 0.125, reference: "https://developers.openai.com/api/docs/pricing"),
        "claude-opus-5-5": Price(input: 4, output: 20, cacheRead: 0.2, cacheWrite: 5, reference: "https://platform.claude.com/docs/en/about-claude/pricing"),
        "claude-sonnet-5-5": Price(input: 2, output: 10, cacheRead: 0.1, cacheWrite: 2.5, reference: "https://platform.claude.com/docs/en/about-claude/pricing")
    ].merging(Settings.addedPrices) { current, _ in current }
    private var pricingCatalogVersion: Int? = 1

    private static let addedPrices: [String: Price] = [
        "gpt-6.2-sol": Price(input: 2, output: 10, cacheRead: 0.1, cacheWrite: 2.5, reference: "https://developers.openai.com/api/docs/pricing", date: "2026-12-02"),
        "gpt-5.6-sol": Price(input: 5, output: 30, cacheRead: 0.5, cacheWrite: 6.25, reference: "https://developers.openai.com/api/docs/pricing", date: "2026-12-02"),
        "gpt-5.6-terra": Price(input: 2, output: 12, cacheRead: 0.2, cacheWrite: 2.5, reference: "https://developers.openai.com/api/docs/pricing", date: "2026-12-02"),
        "gpt-5.6-luna": Price(input: 0.2, output: 1.2, cacheRead: 0.02, cacheWrite: 0.25, reference: "https://developers.openai.com/api/docs/pricing", date: "2026-12-02"),
        "codex-auto-review": Price(input: 0, output: 0, reference: "https://help.openai.com/en/articles/11369540-using-codex-with-your-chatgpt-plan", date: "2026-12-02"),
        "deepseek-flash": Price(input: 0.3, output: 1.2, cacheRead: 0.006, cacheWrite: 0.3, reference: "https://api-docs.deepseek.com/quick_start/pricing/", date: "2026-12-02"),
        "deepseek-v4-pro": Price(input: 1.32, output: 3.96, cacheRead: 0.044, cacheWrite: 1.32, reference: "https://api-docs.deepseek.com/quick_start/pricing/", date: "2026-12-02"),
        "gemini-4-neon": Price(input: 3, output: 15, cacheRead: 0.15, cacheWrite: 3, reference: "https://aistudio.google.com/docs/pricing#gemini-4-neon", date: "2026-12-02"),
        "gemini-4-hydrogen": Price(input: 1.5, output: 7.5, cacheRead: 0.075, cacheWrite: 1.5, reference: "https://aistudio.google.com/docs/pricing#gemini-4-hydrogen", date: "2026-12-02"),
        "gemini-3.8-flash": Price(input: 0.75, output: 3.75, cacheRead: 0.075, cacheWrite: 0.75, reference: "https://aistudio.google.com/docs/pricing#gemini-3.8-flash", date: "2026-12-02"),
        "claude-fable-5-2": Price(input: 8, output: 40, cacheRead: 0.2, cacheWrite: 10, reference: "https://platform.claude.com/docs/en/about-claude/pricing", date: "2026-12-02"),
        "glm-5.4": Price(input: 1.4, output: 4.4, cacheRead: 0.26, cacheWrite: 1.4, reference: "https://docs.z.ai/guides/overview/pricing", date: "2026-12-02"),
    ]
    public init() {}

    mutating func upgradePricingCatalog() -> Bool {
        guard pricingCatalogVersion == nil else { return false }
        prices.merge(Self.addedPrices) { current, _ in current }
        pricingCatalogVersion = 1
        return true
    }

    public mutating func applyDefaultLocations(_ defaults: [Location]) -> Bool {
        if locations.isEmpty {
            guard !defaults.isEmpty else { return false }
            locations = defaults
            knownSources = defaults.map(\.source)
            return true
        }
        let currentSources = Set(locations.map(\.source))
        guard currentSources == ["codex", "claude", "dsh"] else { return false }
        let known = Set(knownSources ?? ["codex", "claude", "dsh"])
        let missing = defaults.filter { !known.contains($0.source) && !currentSources.contains($0.source) }
        guard !missing.isEmpty else { return false }
        locations.append(contentsOf: missing)
        knownSources = (knownSources ?? ["codex", "claude", "dsh"]) + missing.map(\.source)
        return true
    }
}
