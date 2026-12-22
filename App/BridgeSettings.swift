import Foundation

/// Debug/TestFlight-only bridge endpoint and model choice, persisted on the
/// device so phone testing does not need an Xcode rebuild per model. Xcode
/// launch settings and `Config.xcconfig` still work as the initial values;
/// anything saved here wins. App Store builds ignore this entirely (the
/// bridge client itself is gated to DEBUG/TestFlight in `SillChatSession`).
enum BridgeSettings {
    static let urlKey = "sill.bridgeURL"
    static let tokenKey = "sill.bridgeToken"
    static let modelKey = "sill.bridgeModel"
    static let defaultModel = "proxy:muse-ember-1.1"

    static var urlString: String {
        get { UserDefaults.standard.string(forKey: urlKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: urlKey) }
    }

    static var token: String {
        get { UserDefaults.standard.string(forKey: tokenKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: tokenKey) }
    }

    static var model: String {
        get {
            let saved = UserDefaults.standard.string(forKey: modelKey) ?? ""
            return saved.isEmpty ? defaultModel : saved
        }
        set { UserDefaults.standard.set(newValue, forKey: modelKey) }
    }

    /// The effective endpoint: saved value first, then the launch config.
    static func effectiveURL(configured: URL?) -> URL? {
        let saved = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty, let url = URL(string: saved),
           url.scheme == "http" || url.scheme == "https",
           let host = url.host, !host.isEmpty {
            return url
        }
        return configured
    }

    static func effectiveToken(configured: String) -> String {
        let saved = token.trimmingCharacters(in: .whitespacesAndNewlines)
        return saved.isEmpty ? configured : saved
    }

    /// One picker row: a bare model and every reasoning level its backend
    /// accepts. The bridge's live list replaces the built-in one once loaded.
    struct ModelChoice: Codable, Identifiable {
        let label: String
        /// Bare selector without `#effort` (for example `proxy:muse-ember-1.1`).
        let baseValue: String
        let efforts: [String]
        let defaultEffort: String

        var id: String { baseValue }

        /// The full selector for the chosen effort; the model default sends
        /// the bare selector and lets the backend pick.
        func selector(effort: String) -> String {
            effort == defaultEffort ? baseValue : "\(baseValue)#\(effort)"
        }
    }

    static let modelListKey = "sill.bridgeModelList"

    /// The last list the bridge sent, or the built-in one before that.
    static var modelChoices: [ModelChoice] {
        guard let data = UserDefaults.standard.data(forKey: modelListKey),
              let saved = try? JSONDecoder().decode([ModelChoice].self, from: data),
              !saved.isEmpty else { return builtInChoices }
        return saved
    }

    /// `GET /api/config` on the bridge.
    private struct BridgeConfig: Decodable {
        struct Group: Decodable {
            let kind: String
            let models: [String]
            let optionDescriptors: [String: [Descriptor]]
        }
        struct Descriptor: Decodable {
            struct Option: Decodable {
                let id: String
                let isDefault: Bool?
            }
            let options: [Option]
        }
        let groups: [Group]
    }

    /// Asks the bridge which models it can run now and saves the answer.
    static func refreshModels(baseURL: URL, token: String) async throws -> [ModelChoice] {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/config"))
        request.timeoutInterval = 10
        if !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let config = try JSONDecoder().decode(BridgeConfig.self, from: data)
        let names = ["proxy": "Proxy", "opencode": "OpenCode", "claude": "Claude CLI", "codex": "Codex CLI"]
        var seen = Set<String>()
        var choices: [ModelChoice] = []
        for group in config.groups {
            for base in group.models where seen.insert(base).inserted {
                let options = group.optionDescriptors[base]?.first?.options ?? []
                let model = base.split(separator: ":", maxSplits: 1).last.map(String.init) ?? base
                choices.append(ModelChoice(
                    label: builtInChoices.first { $0.baseValue == base }?.label
                        ?? "\(names[group.kind] ?? group.kind) · \(model)",
                    baseValue: base,
                    efforts: options.map(\.id),
                    defaultEffort: options.first { $0.isDefault == true }?.id ?? ""
                ))
            }
        }
        guard !choices.isEmpty else { throw URLError(.cannotParseResponse) }
        UserDefaults.standard.set(try JSONEncoder().encode(choices), forKey: modelListKey)
        return choices
    }

    private static let builtInChoices: [ModelChoice] = [
        ModelChoice(label: "Proxy · Ember 1.1", baseValue: "proxy:muse-ember-1.1",
                    efforts: ["none", "minimal", "low", "medium", "high", "xhigh", "max"],
                    defaultEffort: "high"),
        ModelChoice(label: "Proxy · Claude Opus 4.7", baseValue: "proxy:claude-opus-4-7",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Proxy · Claude Fable 5.2", baseValue: "proxy:claude-fable-5-2",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "low"),
        ModelChoice(label: "Proxy · GPT 6.3 Astra", baseValue: "proxy:gpt-6.3-astra",
                    efforts: ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"],
                    defaultEffort: "low"),
        ModelChoice(label: "Proxy · GPT 5.6 Luna", baseValue: "proxy:gpt-5.6-luna",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "medium"),
        ModelChoice(label: "Proxy · DeepSeek V4.1 Flash", baseValue: "proxy:deepseek-v4.1-flash",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Proxy · GLM 5.3", baseValue: "proxy:glm-5.3",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Proxy · Kimi K3", baseValue: "proxy:kimi-k3",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "OpenCode · Ember 1.1", baseValue: "opencode:opencode-go/muse-ember-1.1",
                    efforts: ["none", "minimal", "low", "medium", "high", "xhigh", "max"],
                    defaultEffort: "high"),
        ModelChoice(label: "OpenCode · DeepSeek V4.1 Flash", baseValue: "opencode:opencode-go/deepseek-v4.1-flash",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "OpenCode · Claude Haiku 5.5", baseValue: "opencode:opencode-go/claude-haiku-5-5",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Claude CLI · Sonnet", baseValue: "claude:sonnet",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Claude CLI · Opus", baseValue: "claude:opus",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Claude CLI · Haiku", baseValue: "claude:haiku",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "high"),
        ModelChoice(label: "Codex CLI · GPT 6.3 Astra", baseValue: "codex:gpt-6.3-astra",
                    efforts: ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"],
                    defaultEffort: "low"),
        ModelChoice(label: "Codex CLI · GPT 5.6 Sol", baseValue: "codex:gpt-5.6-sol",
                    efforts: ["low", "medium", "high", "xhigh", "max", "ultra"],
                    defaultEffort: "low"),
        ModelChoice(label: "Codex CLI · GPT 5.6 Luna", baseValue: "codex:gpt-5.6-luna",
                    efforts: ["low", "medium", "high", "xhigh", "max"], defaultEffort: "medium"),
    ]

    /// Split a saved selector into its bare model and effort. Unknown or
    /// effort-less selectors keep the effort empty so the picker can still
    /// show the saved text.
    static func split(selector: String) -> (base: String, effort: String) {
        guard let hash = selector.lastIndex(of: "#") else { return (selector, "") }
        return (String(selector[..<hash]), String(selector[selector.index(after: hash)...]))
    }

    static func choice(forBase base: String) -> ModelChoice? {
        modelChoices.first { $0.baseValue == base }
    }
}
