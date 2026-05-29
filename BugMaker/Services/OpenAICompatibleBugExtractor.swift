import Foundation
import UniformTypeIdentifiers

struct OpenAICompatibleBugExtractor {
    func extractBug(from imageURLs: [URL], configuration: AIClientConfiguration) async throws -> BugExtractionDraft {
        let images = Array(imageURLs.prefix(8))
        guard !images.isEmpty else {
            throw ExtractionError.noImages
        }

        let contentParts = try makeContentParts(for: images)
        let payload = ChatCompletionRequest(
            model: configuration.modelName,
            messages: [
                ChatMessage(role: "system", content: .text(systemPrompt)),
                ChatMessage(role: "user", content: .parts(contentParts))
            ],
            temperature: 0.2,
            responseFormat: ResponseFormat(type: "json_object")
        )

        var request = URLRequest(url: configuration.endpointURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ExtractionError.invalidResponse
        }

        guard 200..<300 ~= httpResponse.statusCode else {
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
            throw ExtractionError.serviceError(body)
        }

        let decoded: ChatCompletionResponse
        do {
            decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
        } catch {
            throw ExtractionError.responseDecodingFailed(Self.snippet(from: data))
        }

        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw ExtractionError.emptyResponse
        }

        return try decodeDraft(from: content)
    }

    private func makeContentParts(for imageURLs: [URL]) throws -> [ChatContentPart] {
        var parts: [ChatContentPart] = [
            .text("""
            请只分析图片中的聊天记录、报错画面或用户反馈，提取一个 bug 草稿。
            视频不在本次分析范围内；如果图片信息不足，不要编造，字段留空或降低 confidence。
            输出 JSON，字段必须是：
            title, summary, reproductionSteps, expectedResult, actualResult, affectedModule, severity, confidence。
            severity 只能是 low、medium、high、critical。
            confidence 是 0 到 1 的数字。
            """)
        ]

        for url in imageURLs {
            let data = try Data(contentsOf: url)
            let mimeType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "image/png"
            let dataURL = "data:\(mimeType);base64,\(data.base64EncodedString())"
            parts.append(.imageURL(dataURL))
        }

        return parts
    }

    private func decodeDraft(from content: String) throws -> BugExtractionDraft {
        let json = Self.extractJSONObjectText(from: content)
        guard let data = json.data(using: .utf8) else {
            throw ExtractionError.emptyResponse
        }

        let payload: AIDraftPayload
        do {
            payload = try JSONDecoder().decode(AIDraftPayload.self, from: data)
        } catch {
            throw ExtractionError.draftDecodingFailed(Self.snippet(from: json))
        }

        return BugExtractionDraft(
            title: payload.title?.trimmedNonEmpty ?? "未命名 Bug",
            summary: payload.summary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            reproductionSteps: payload.reproductionSteps ?? [],
            expectedResult: payload.expectedResult?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            actualResult: payload.actualResult?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            affectedModule: payload.affectedModule?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            severity: payload.severity?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "medium",
            confidence: min(max(payload.confidence ?? 0.5, 0), 1)
        )
    }

    private static func extractJSONObjectText(from content: String) -> String {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)

        if text.hasPrefix("```") {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            text = lines
                .dropFirst()
                .dropLast(lines.last?.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") == true ? 1 : 0)
                .joined(separator: "\n")
        }

        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") else {
            return text
        }

        return String(text[start...end])
    }

    private static func snippet(from data: Data, limit: Int = 700) -> String {
        snippet(from: String(data: data, encoding: .utf8) ?? "<non-utf8 response>", limit: limit)
    }

    private static func snippet(from text: String, limit: Int = 700) -> String {
        let compact = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard compact.count > limit else {
            return compact
        }

        return "\(compact.prefix(limit))..."
    }

    private var systemPrompt: String {
        """
        你是一个面向独立开发者的 bug triage 助手。你的任务是从用户聊天截图或应用截图中整理 bug 记录草稿。
        只基于图片中的证据输出，不要补充未出现的事实。
        用简洁中文输出字段内容，最终必须返回一个 JSON object，不要返回 Markdown。
        """
    }
}

enum ExtractionError: LocalizedError {
    case noImages
    case invalidResponse
    case emptyResponse
    case serviceError(String)
    case responseDecodingFailed(String)
    case draftDecodingFailed(String)

    var errorDescription: String? {
        switch self {
        case .noImages:
            "没有可分析的图片附件"
        case .invalidResponse:
            "AI 服务返回了无效响应"
        case .emptyResponse:
            "AI 服务没有返回可用内容"
        case .serviceError(let message):
            "AI 服务请求失败：\(message)"
        case .responseDecodingFailed(let message):
            "AI 服务返回的不是 OpenAI-compatible chat/completions 格式。请检查 Endpoint 是否类似 /v1/chat/completions。返回片段：\(message)"
        case .draftDecodingFailed(let message):
            "AI 返回了内容，但不是可识别的 Bug JSON 草稿。返回片段：\(message)"
        }
    }
}

private struct ChatCompletionRequest: Encodable {
    var model: String
    var messages: [ChatMessage]
    var temperature: Double
    var responseFormat: ResponseFormat

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case temperature
        case responseFormat = "response_format"
    }
}

private struct ResponseFormat: Encodable {
    var type: String
}

private struct ChatMessage: Encodable {
    var role: String
    var content: ChatContent
}

private enum ChatContent: Encodable {
    case text(String)
    case parts([ChatContentPart])

    func encode(to encoder: Encoder) throws {
        switch self {
        case .text(let text):
            var container = encoder.singleValueContainer()
            try container.encode(text)
        case .parts(let parts):
            var container = encoder.singleValueContainer()
            try container.encode(parts)
        }
    }
}

private enum ChatContentPart: Encodable {
    case text(String)
    case imageURL(String)

    enum CodingKeys: String, CodingKey {
        case type
        case text
        case imageURL = "image_url"
    }

    enum ImageURLKeys: String, CodingKey {
        case url
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case .text(let text):
            try container.encode("text", forKey: .type)
            try container.encode(text, forKey: .text)
        case .imageURL(let url):
            try container.encode("image_url", forKey: .type)
            var imageContainer = container.nestedContainer(keyedBy: ImageURLKeys.self, forKey: .imageURL)
            try imageContainer.encode(url, forKey: .url)
        }
    }
}

private struct ChatCompletionResponse: Decodable {
    var choices: [Choice]

    struct Choice: Decodable {
        var message: Message
    }

    struct Message: Decodable {
        var content: String?

        enum CodingKeys: String, CodingKey {
            case content
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            content = try container.decodeIfPresent(FlexibleMessageContent.self, forKey: .content)?.text
        }
    }
}

private struct AIDraftPayload: Decodable {
    var title: String?
    var summary: String?
    var reproductionSteps: [String]?
    var expectedResult: String?
    var actualResult: String?
    var affectedModule: String?
    var severity: String?
    var confidence: Double?

    enum CodingKeys: String, CodingKey {
        case title
        case summary
        case description
        case reproductionSteps
        case reproduction_steps
        case steps
        case expectedResult
        case expected_result
        case actualResult
        case actual_result
        case affectedModule
        case affected_module
        case module
        case severity
        case confidence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = container.decodeFlexibleStringIfPresent(forKey: .title)
        summary = container.decodeFlexibleStringIfPresent(forKey: .summary)
            ?? container.decodeFlexibleStringIfPresent(forKey: .description)
        reproductionSteps = container.decodeFlexibleStringArrayIfPresent(forKeys: [.reproductionSteps, .reproduction_steps, .steps])
        expectedResult = container.decodeFlexibleStringIfPresent(forKey: .expectedResult)
            ?? container.decodeFlexibleStringIfPresent(forKey: .expected_result)
        actualResult = container.decodeFlexibleStringIfPresent(forKey: .actualResult)
            ?? container.decodeFlexibleStringIfPresent(forKey: .actual_result)
        affectedModule = container.decodeFlexibleStringIfPresent(forKey: .affectedModule)
            ?? container.decodeFlexibleStringIfPresent(forKey: .affected_module)
            ?? container.decodeFlexibleStringIfPresent(forKey: .module)
        severity = container.decodeFlexibleStringIfPresent(forKey: .severity)
        confidence = container.decodeFlexibleDoubleIfPresent(forKey: .confidence)
    }
}

private enum FlexibleMessageContent: Decodable {
    case text(String)
    case parts([String])

    var text: String {
        switch self {
        case .text(let text):
            text
        case .parts(let parts):
            parts.joined(separator: "\n")
        }
    }

    init(from decoder: Decoder) throws {
        let singleValueContainer = try decoder.singleValueContainer()
        if let text = try? singleValueContainer.decode(String.self) {
            self = .text(text)
            return
        }

        if let parts = try? singleValueContainer.decode([MessageContentPart].self) {
            self = .parts(parts.compactMap(\.text))
            return
        }

        self = .text("")
    }
}

private struct MessageContentPart: Decodable {
    var text: String?
}

private enum FlexibleStringValue: Decodable {
    case string(String)
    case number(Double)
    case bool(Bool)

    var stringValue: String {
        switch self {
        case .string(let value):
            value
        case .number(let value):
            value.formatted()
        case .bool(let value):
            value ? "true" : "false"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()

        if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else {
            self = .bool(try container.decode(Bool.self))
        }
    }
}

private extension KeyedDecodingContainer {
    func decodeFlexibleStringIfPresent(forKey key: Key) -> String? {
        guard let value = try? decodeIfPresent(FlexibleStringValue.self, forKey: key) else {
            return nil
        }

        let trimmed = value.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func decodeFlexibleStringArrayIfPresent(forKeys keys: [Key]) -> [String]? {
        for key in keys {
            if let values = try? decodeIfPresent([FlexibleStringValue].self, forKey: key) {
                let normalized = values
                    .map(\.stringValue)
                    .flatMap(Self.splitSteps)
                if !normalized.isEmpty {
                    return normalized
                }
            }

            if let value = decodeFlexibleStringIfPresent(forKey: key) {
                let normalized = Self.splitSteps(value)
                if !normalized.isEmpty {
                    return normalized
                }
            }
        }

        return nil
    }

    func decodeFlexibleDoubleIfPresent(forKey key: Key) -> Double? {
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return value
        }

        guard let text = decodeFlexibleStringIfPresent(forKey: key) else {
            return nil
        }

        let normalized = text
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(normalized) else {
            return nil
        }

        return text.contains("%") ? value / 100 : value
    }

    private static func splitSteps(_ value: String) -> [String] {
        value
            .components(separatedBy: .newlines)
            .map {
                $0.replacingOccurrences(
                    of: #"^\s*(?:[-*]|\d+[\.)、])\s*"#,
                    with: "",
                    options: .regularExpression
                )
                .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }
}

private extension String {
    var trimmedNonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
