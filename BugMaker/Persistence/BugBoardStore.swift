import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class BugBoardStore {
    var records: [BugRecord] = []
    var selectedRecordID: UUID?
    var searchText = ""
    var lastErrorMessage: String?
    var settings = AISettingsStore()

    @ObservationIgnored private let repository = BugRepository()
    @ObservationIgnored private let captureService = ScreenCaptureService()
    @ObservationIgnored private let extractor = OpenAICompatibleBugExtractor()

    init() {
        load()
    }

    var selectedRecord: BugRecord? {
        guard let selectedRecordID else { return nil }
        return records.first { $0.id == selectedRecordID }
    }

    func records(for status: BoardStatus) -> [BugRecord] {
        records
            .filter { $0.status == status }
            .filter(matchesSearch)
            .sorted { $0.createdAt > $1.createdAt }
    }

    func count(for status: BoardStatus) -> Int {
        records.filter { $0.status == status }.count
    }

    func createEmptyBug() {
        let record = BugRecord(
            title: "未命名 Bug",
            source: "手动创建",
            aiState: settings.isReady ? .ready : .notConfigured
        )

        records.insert(record, at: 0)
        selectedRecordID = record.id
        save()
    }

    func importAttachmentsWithPanel() {
        let panel = NSOpenPanel()
        panel.title = "导入截图、图片或录屏"
        panel.prompt = "导入"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .movie, .audiovisualContent, .pdf, .plainText]

        guard panel.runModal() == .OK, !panel.urls.isEmpty else {
            return
        }

        createBug(from: panel.urls, source: "导入附件")
    }

    func captureScreenshot() {
        Task {
            do {
                let url = try await captureService.captureInteractiveScreenshot()
                createBug(from: [url], source: "截图")
                try? FileManager.default.removeItem(at: url)
            } catch {
                showError(error)
            }
        }
    }

    func recordScreenArea() {
        Task {
            do {
                let url = try await captureService.recordInteractiveVideo()
                createBug(from: [url], source: "录屏")
                try? FileManager.default.removeItem(at: url)
            } catch {
                showError(error)
            }
        }
    }

    func extractSelectedBug() {
        guard let selectedRecordID else { return }
        extractBug(id: selectedRecordID)
    }

    func extractBug(id: UUID) {
        guard let index = records.firstIndex(where: { $0.id == id }) else {
            return
        }

        guard let configuration = settings.configuration else {
            records[index].aiState = .notConfigured
            records[index].updatedAt = Date()
            save()
            return
        }

        let imageURLs = records[index].attachments
            .filter { $0.kind == .image }
            .map { repository.attachmentURL(for: $0) }

        guard !imageURLs.isEmpty else {
            records[index].aiState = .noImages
            records[index].updatedAt = Date()
            save()
            return
        }

        records[index].aiState = .extracting
        records[index].aiErrorMessage = nil
        records[index].updatedAt = Date()
        save()

        Task {
            do {
                let draft = try await extractor.extractBug(from: imageURLs, configuration: configuration)
                apply(draft, to: id)
            } catch {
                markExtractionFailed(id: id, error: error)
            }
        }
    }

    func update(_ record: BugRecord) {
        guard let index = records.firstIndex(where: { $0.id == record.id }) else {
            return
        }

        var updated = record
        updated.updatedAt = Date()
        records[index] = updated
        save()
    }

    func persistRecords() {
        save()
    }

    func move(_ record: BugRecord, to status: BoardStatus) {
        guard let index = records.firstIndex(where: { $0.id == record.id }) else {
            return
        }

        records[index].status = status
        records[index].updatedAt = Date()
        save()
    }

    func delete(_ record: BugRecord) {
        records.removeAll { $0.id == record.id }
        if selectedRecordID == record.id {
            selectedRecordID = records.first?.id
        }
        save()
    }

    func attachmentURL(for attachment: BugAttachment) -> URL {
        repository.attachmentURL(for: attachment)
    }

    func openAttachment(_ attachment: BugAttachment) {
        NSWorkspace.shared.open(repository.attachmentURL(for: attachment))
    }

    func revealAttachment(_ attachment: BugAttachment) {
        NSWorkspace.shared.activateFileViewerSelecting([repository.attachmentURL(for: attachment)])
    }

    private func createBug(from urls: [URL], source: String) {
        do {
            let id = UUID()
            let attachments = try repository.importAttachments(from: urls, for: id)
            let hasImages = attachments.contains { $0.kind == .image }
            let record = BugRecord(
                id: id,
                title: defaultTitle(for: attachments),
                source: source,
                status: .inbox,
                aiState: hasImages ? (settings.isReady ? .ready : .notConfigured) : .noImages,
                attachments: attachments
            )

            records.insert(record, at: 0)
            selectedRecordID = record.id
            save()

            if hasImages, settings.autoExtractOnImport, settings.isReady {
                extractBug(id: id)
            }
        } catch {
            showError(error)
        }
    }

    private func load() {
        do {
            records = try repository.loadRecords()
            if records.isEmpty {
                let recoveredRecords = try repository.recoverRecordsFromOrphanAttachments()
                if !recoveredRecords.isEmpty {
                    records = recoveredRecords
                    lastErrorMessage = "已从本地附件恢复 \(recoveredRecords.count) 条记录。"
                    save()
                }
            }
            normalizeLegacyExtractionErrors()
            selectedRecordID = records.first?.id
        } catch {
            showError(error)
        }
    }

    private func save() {
        do {
            try repository.saveRecords(records)
        } catch {
            showError(error)
        }
    }

    private func apply(_ draft: BugExtractionDraft, to id: UUID) {
        guard let index = records.firstIndex(where: { $0.id == id }) else {
            return
        }

        records[index].title = draft.title
        records[index].summary = draft.summary
        records[index].reproductionSteps = draft.reproductionSteps
        records[index].expectedResult = draft.expectedResult
        records[index].actualResult = draft.actualResult
        records[index].affectedModule = draft.affectedModule
        records[index].severity = BugSeverity(aiValue: draft.severity)
        records[index].confidence = draft.confidence
        records[index].aiState = .extracted
        records[index].status = .needsReview
        records[index].updatedAt = Date()
        save()
    }

    private func markExtractionFailed(id: UUID, error: Error) {
        guard let index = records.firstIndex(where: { $0.id == id }) else {
            return
        }

        records[index].aiState = .failed
        records[index].aiErrorMessage = error.localizedDescription
        records[index].updatedAt = Date()
        save()
        showError(error)
    }

    private func matchesSearch(_ record: BugRecord) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return true
        }

        return [
            record.title,
            record.summary,
            record.affectedModule,
            record.source,
            record.actualResult,
            record.expectedResult
        ]
        .joined(separator: " ")
        .localizedCaseInsensitiveContains(query)
    }

    private func defaultTitle(for attachments: [BugAttachment]) -> String {
        if let firstImage = attachments.first(where: { $0.kind == .image }) {
            return "待提取：\(firstImage.originalName)"
        }

        if let firstVideo = attachments.first(where: { $0.kind == .video }) {
            return "录屏附件：\(firstVideo.originalName)"
        }

        return "新 Bug 记录"
    }

    private func showError(_ error: Error) {
        if let localizedError = error as? LocalizedError, let description = localizedError.errorDescription {
            lastErrorMessage = description
        } else {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func normalizeLegacyExtractionErrors() {
        var didChange = false
        for index in records.indices where records[index].aiErrorMessage == "The data couldn’t be read because it isn’t in the correct format." {
            records[index].aiErrorMessage = "上一版无法解析 AI 服务返回。请重新执行 AI 提取；如果仍失败，会显示更具体的 Endpoint 或 JSON 草稿格式原因。"
            didChange = true
        }

        if didChange {
            save()
        }
    }
}
