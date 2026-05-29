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

    private func ensureDirectoriesExist() throws {
        try fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: attachmentsDirectory, withIntermediateDirectories: true)
    }

    private static func kind(for url: URL) -> AttachmentKind {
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
}
