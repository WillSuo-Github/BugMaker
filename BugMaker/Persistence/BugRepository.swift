import Foundation
import UniformTypeIdentifiers

struct BugRepository {
    private let fileManager: FileManager
    let baseDirectory: URL

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        self.baseDirectory = appSupport.appendingPathComponent("BugMaker", isDirectory: true)
    }

    private var recordsURL: URL {
        baseDirectory.appendingPathComponent("records.json")
    }

    private var attachmentsDirectory: URL {
        baseDirectory.appendingPathComponent("Attachments", isDirectory: true)
    }

    private var backupsDirectory: URL {
        baseDirectory.appendingPathComponent("Backups", isDirectory: true)
    }

    func loadRecords() throws -> [BugRecord] {
        guard fileManager.fileExists(atPath: recordsURL.path) else {
            return []
        }

        let data = try Data(contentsOf: recordsURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([BugRecord].self, from: data)
    }

    func saveRecords(_ records: [BugRecord]) throws {
        try ensureDirectoriesExist()

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        let data = try encoder.encode(records)
        try backupExistingRecordsIfNeeded(beforeWriting: data)
        try data.write(to: recordsURL, options: [.atomic])
    }

    func importAttachments(from urls: [URL], for bugID: UUID) throws -> [BugAttachment] {
        try ensureDirectoriesExist()

        return try urls.map { sourceURL in
            let accessed = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if accessed {
                    sourceURL.stopAccessingSecurityScopedResource()
                }
            }

            let originalName = sourceURL.lastPathComponent
            let fileExtension = sourceURL.pathExtension.isEmpty ? "dat" : sourceURL.pathExtension
            let storedName = "\(bugID.uuidString)-\(UUID().uuidString).\(fileExtension)"
            let relativePath = "Attachments/\(storedName)"
            let destinationURL = baseDirectory.appendingPathComponent(relativePath)

            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.copyItem(at: sourceURL, to: destinationURL)

            return BugAttachment(
                originalName: originalName,
                fileName: storedName,
                relativePath: relativePath,
                kind: Self.kind(for: sourceURL)
            )
        }
    }

    func attachmentURL(for attachment: BugAttachment) -> URL {
        baseDirectory.appendingPathComponent(attachment.relativePath)
    }

    func recoverRecordsFromOrphanAttachments() throws -> [BugRecord] {
        guard fileManager.fileExists(atPath: attachmentsDirectory.path) else {
            return []
        }

        let attachmentURLs = try fileManager.contentsOfDirectory(
            at: attachmentsDirectory,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { !$0.hasDirectoryPath }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var grouped: [UUID: [BugAttachment]] = [:]
        for url in attachmentURLs {
            guard let bugID = Self.bugID(fromStoredFileName: url.lastPathComponent) else {
                continue
            }

            let resourceValues = try? url.resourceValues(forKeys: [.creationDateKey])
            let createdAt = resourceValues?.creationDate ?? Date()
            let attachment = BugAttachment(
                originalName: url.lastPathComponent,
                fileName: url.lastPathComponent,
                relativePath: "Attachments/\(url.lastPathComponent)",
                kind: Self.kind(for: url),
                createdAt: createdAt
            )
            grouped[bugID, default: []].append(attachment)
        }

        return grouped.map { bugID, attachments in
            let createdAt = attachments.map(\.createdAt).min() ?? Date()
            return BugRecord(
                id: bugID,
                title: "恢复附件：\(attachments.first?.originalName ?? "Bug")",
                summary: "从本地附件目录恢复的记录，请重新执行 AI 提取或手动补充描述。",
                source: "本地恢复",
                status: .inbox,
                aiState: attachments.contains { $0.kind == .image } ? .ready : .noImages,
                attachments: attachments.sorted { $0.createdAt < $1.createdAt },
                createdAt: createdAt,
                updatedAt: Date()
            )
        }
        .sorted { $0.createdAt > $1.createdAt }
    }

    private func ensureDirectoriesExist() throws {
        try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)
    }

    private func backupExistingRecordsIfNeeded(beforeWriting newData: Data) throws {
        guard fileManager.fileExists(atPath: recordsURL.path) else {
            return
        }

        let currentData = try Data(contentsOf: recordsURL)
        guard currentData != newData, currentData.count > 4 else {
            return
        }

        try fileManager.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        if let latestBackup = try latestBackupURL(),
           let attributes = try? fileManager.attributesOfItem(atPath: latestBackup.path),
           let modificationDate = attributes[.modificationDate] as? Date,
           Date().timeIntervalSince(modificationDate) < 60 {
            return
        }

        let timestamp = Self.backupTimestampFormatter.string(from: Date())
        let backupURL = backupsDirectory.appendingPathComponent("records-\(timestamp).json")
        try currentData.write(to: backupURL, options: [.atomic])
        try pruneBackups(keeping: 20)
    }

    private func latestBackupURL() throws -> URL? {
        guard fileManager.fileExists(atPath: backupsDirectory.path) else {
            return nil
        }

        return try fileManager.contentsOfDirectory(
            at: backupsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension == "json" }
        .sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lhsDate > rhsDate
        }
        .first
    }

    private func pruneBackups(keeping limit: Int) throws {
        let backups = try fileManager.contentsOfDirectory(
            at: backupsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension == "json" }
        .sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lhsDate > rhsDate
        }

        for backup in backups.dropFirst(limit) {
            try fileManager.removeItem(at: backup)
        }
    }

    private static func bugID(fromStoredFileName fileName: String) -> UUID? {
        guard fileName.count >= 36 else {
            return nil
        }

        return UUID(uuidString: String(fileName.prefix(36)))
    }

    static func kind(for url: URL) -> AttachmentKind {
        guard let type = UTType(filenameExtension: url.pathExtension) else {
            return .file
        }

        if type.conforms(to: .image) {
            return .image
        }

        if type.conforms(to: .movie) || type.conforms(to: .audiovisualContent) {
            return .video
        }

        return .file
    }

    private static let backupTimestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}
