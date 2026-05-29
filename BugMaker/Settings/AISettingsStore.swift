import Foundation
import Observation

struct AIClientConfiguration: Equatable, Sendable {
    var providerName: String
    var endpointURL: URL
    var apiKey: String
    var modelName: String
}

@MainActor
@Observable
final class AISettingsStore {
    private let defaults = UserDefaults.standard
    private let apiKeyAccount = "vision-api-key"

    var providerName: String {
        didSet { defaults.set(providerName, forKey: Keys.providerName) }
    }

    var endpoint: String {
        didSet { defaults.set(endpoint, forKey: Keys.endpoint) }
    }

    var modelName: String {
        didSet { defaults.set(modelName, forKey: Keys.modelName) }
    }

    var apiKey: String {
        didSet { KeychainStore.save(apiKey, account: apiKeyAccount) }
    }

    var autoExtractOnImport: Bool {
        didSet { defaults.set(autoExtractOnImport, forKey: Keys.autoExtractOnImport) }
    }

    init() {
        self.providerName = defaults.string(forKey: Keys.providerName) ?? "OpenAI Compatible"
        self.endpoint = defaults.string(forKey: Keys.endpoint) ?? "https://api.openai.com/v1/chat/completions"
        self.modelName = defaults.string(forKey: Keys.modelName) ?? "gpt-4.1-mini"
        self.apiKey = KeychainStore.read(account: apiKeyAccount)

        if defaults.object(forKey: Keys.autoExtractOnImport) == nil {
            self.autoExtractOnImport = true
        } else {
            self.autoExtractOnImport = defaults.bool(forKey: Keys.autoExtractOnImport)
        }
    }

    var isReady: Bool {
        configuration != nil
    }

    var configuration: AIClientConfiguration? {
        guard
            let endpointURL = URL(string: endpoint.trimmingCharacters(in: .whitespacesAndNewlines)),
            !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            !modelName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return nil
        }

        return AIClientConfiguration(
            providerName: providerName.trimmingCharacters(in: .whitespacesAndNewlines),
            endpointURL: endpointURL,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            modelName: modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private enum Keys {
        static let providerName = "ai.providerName"
        static let endpoint = "ai.endpoint"
        static let modelName = "ai.modelName"
        static let autoExtractOnImport = "ai.autoExtractOnImport"
    }
}
