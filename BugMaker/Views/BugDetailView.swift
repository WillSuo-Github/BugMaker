import AppKit
import SwiftUI

struct BugDetailView: View {
    @Binding var record: BugRecord
    @Bindable var store: BugBoardStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                metadata
                textSection(title: "问题描述", text: $record.summary, height: 92)
                stepsSection
                textSection(title: "实际结果", text: $record.actualResult, height: 72)
                textSection(title: "期望结果", text: $record.expectedResult, height: 72)
                attachmentsSection

                if let error = record.aiErrorMessage, !error.isEmpty {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(18)
        }
        .background(.regularMaterial)
        .onChange(of: record) {
            store.persistRecords()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("标题", text: $record.title)
                    .font(.title3.weight(.semibold))
                    .textFieldStyle(.plain)

                Spacer()

                Button {
                    store.extractBug(id: record.id)
                } label: {
                    Label("AI 提取", systemImage: "wand.and.stars")
                }
                .disabled(!store.settings.isReady || record.aiState == .extracting)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                Label(record.aiState.title, systemImage: aiStateSymbol)
                    .foregroundStyle(aiStateTint)

                if let confidence = record.confidence {
                    Text("置信度 \(confidence.percentageText)")
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(AppFormatters.shortDateTime.string(from: record.createdAt))
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
        }
    }

    private var metadata: some View {
        Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                Text("状态")
                    .foregroundStyle(.secondary)
                Picker("状态", selection: $record.status) {
                    ForEach(BoardStatus.allCases) { status in
                        Label(status.title, systemImage: status.symbolName)
                            .tag(status)
                    }
                }
                .labelsHidden()
            }

            GridRow {
                Text("严重程度")
                    .foregroundStyle(.secondary)
                Picker("严重程度", selection: $record.severity) {
                    ForEach(BugSeverity.allCases) { severity in
                        Text(severity.title)
                            .tag(severity)
                    }
                }
                .labelsHidden()
            }

            GridRow {
                Text("模块")
                    .foregroundStyle(.secondary)
                TextField("例如：同步、支付、登录", text: $record.affectedModule)
            }

            GridRow {
                Text("来源")
                    .foregroundStyle(.secondary)
                TextField("例如：微信群、用户邮件、TestFlight", text: $record.source)
            }
        }
        .font(.callout)
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("复现步骤")
                    .font(.headline)
                Spacer()
                Button {
                    record.reproductionSteps.append("")
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .help("添加步骤")
            }

            if record.reproductionSteps.isEmpty {
                Text("暂无复现步骤")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(record.reproductionSteps.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1).")
                            .foregroundStyle(.secondary)
                            .frame(width: 24, alignment: .trailing)

                        TextField("步骤", text: $record.reproductionSteps[index], axis: .vertical)

                        Button {
                            record.reproductionSteps.remove(at: index)
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("删除步骤")
                    }
                }
            }
        }
    }

    private var attachmentsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("附件")
                .font(.headline)

            if record.attachments.isEmpty {
                Text("暂无附件")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(record.attachments) { attachment in
                    AttachmentRow(
                        attachment: attachment,
                        url: store.attachmentURL(for: attachment),
                        open: { store.openAttachment(attachment) },
                        reveal: { store.revealAttachment(attachment) }
                    )
                }
            }
        }
    }

    private func textSection(title: String, text: Binding<String>, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            TextEditor(text: text)
                .font(.callout)
                .scrollContentBackground(.hidden)
                .frame(minHeight: height)
                .padding(6)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var aiStateSymbol: String {
        switch record.aiState {
        case .notConfigured: "key"
        case .noImages: "video"
        case .ready: "sparkles"
        case .extracting: "sparkles"
        case .extracted: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var aiStateTint: Color {
        switch record.aiState {
        case .notConfigured, .noImages: .secondary
        case .ready, .extracting: .blue
        case .extracted: .green
        case .failed: .red
        }
    }
}

private struct AttachmentRow: View {
    let attachment: BugAttachment
    let url: URL
    let open: () -> Void
    let reveal: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            AttachmentThumbnail(kind: attachment.kind, url: url)
                .frame(width: 52, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(attachment.originalName)
                    .font(.callout)
                    .lineLimit(1)
                Text(attachment.kind.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(action: open) {
                Image(systemName: "arrow.up.right.square")
            }
            .buttonStyle(.borderless)
            .help("打开附件")

            Button(action: reveal) {
                Image(systemName: "folder")
            }
            .buttonStyle(.borderless)
            .help("在 Finder 中显示")
        }
        .padding(8)
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct AttachmentThumbnail: View {
    let kind: AttachmentKind
    let url: URL

    var body: some View {
        Group {
            if kind == .image, let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: symbolName)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
    }

    private var symbolName: String {
        switch kind {
        case .image: "photo"
        case .video: "video"
        case .file: "doc"
        }
    }
}
