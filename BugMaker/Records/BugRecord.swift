import Foundation

enum BoardStatus: String, CaseIterable, Codable, Identifiable, Sendable {
    case inbox
    case needsReview
    case ready
    case inProgress
    case verifying
    case done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "收件箱"
        case .needsReview: "待确认"
        case .ready: "待修复"
        case .inProgress: "修复中"
        case .verifying: "待验证"
        case .done: "已完成"
        }
    }

    var symbolName: String {
        switch self {
        case .inbox: "tray"
        case .needsReview: "checklist.unchecked"
        case .ready: "wrench.and.screwdriver"
        case .inProgress: "hammer"
        case .verifying: "checkmark.seal"
        case .done: "checkmark.circle"
        }
    }
}

enum BugSeverity: String, CaseIterable, Codable, Identifiable, Sendable {
    case low
    case medium
    case high
    case critical

    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: "低"
        case .medium: "中"
        case .high: "高"
        case .critical: "严重"
        }
    }

    init(aiValue: String?) {
        let normalized = aiValue?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "critical", "blocker", "p0", "严重", "致命":
            self = .critical
        case "high", "p1", "高":
            self = .high
        case "low", "minor", "p3", "低":
            self = .low
        default:
            self = .medium
        }
    }
}

enum AttachmentKind: String, Codable, Sendable {
    case image
    case video
    case file

    var title: String {
        switch self {
        case .image: "图片"
        case .video: "录屏"
        case .file: "文件"
        }
    }
}

enum AIExtractionState: String, Codable, Sendable {
    case notConfigured
    case noImages
    case ready
    case extracting
    case extracted
    case failed

    var title: String {
        switch self {
        case .notConfigured: "未配置"
        case .noImages: "无图片"
        case .ready: "待提取"
        case .extracting: "提取中"
        case .extracted: "已提取"
        case .failed: "提取失败"
        }
    }
}

struct BugAttachment: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var originalName: String
    var fileName: String
    var relativePath: String
    var kind: AttachmentKind
    var createdAt: Date

    init(
        id: UUID = UUID(),
        originalName: String,
        fileName: String,
        relativePath: String,
        kind: AttachmentKind,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.originalName = originalName
        self.fileName = fileName
        self.relativePath = relativePath
        self.kind = kind
        self.createdAt = createdAt
    }
}

struct BugRecord: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var title: String
    var summary: String
    var reproductionSteps: [String]
    var expectedResult: String
    var actualResult: String
    var affectedModule: String
    var source: String
    var severity: BugSeverity
    var status: BoardStatus
    var confidence: Double?
    var aiState: AIExtractionState
    var aiErrorMessage: String?
    var attachments: [BugAttachment]
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        summary: String = "",
        reproductionSteps: [String] = [],
        expectedResult: String = "",
        actualResult: String = "",
        affectedModule: String = "",
        source: String = "",
        severity: BugSeverity = .medium,
        status: BoardStatus = .inbox,
        confidence: Double? = nil,
        aiState: AIExtractionState = .ready,
        aiErrorMessage: String? = nil,
        attachments: [BugAttachment] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.reproductionSteps = reproductionSteps
        self.expectedResult = expectedResult
        self.actualResult = actualResult
        self.affectedModule = affectedModule
        self.source = source
        self.severity = severity
        self.status = status
        self.confidence = confidence
        self.aiState = aiState
        self.aiErrorMessage = aiErrorMessage
        self.attachments = attachments
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct BugExtractionDraft: Codable, Equatable, Sendable {
    var title: String
    var summary: String
    var reproductionSteps: [String]
    var expectedResult: String
    var actualResult: String
    var affectedModule: String
    var severity: String
    var confidence: Double
}
