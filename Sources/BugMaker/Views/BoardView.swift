import SwiftUI

struct BoardView: View {
    @Bindable var store: BugBoardStore

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(store.visibleStatuses) { status in
                    BugColumnView(status: status, store: store)
                }
            }
            .padding(16)
        }
        .background(.background)
    }
}

private struct BugColumnView: View {
    let status: BoardStatus
    @Bindable var store: BugBoardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: status.symbolName)
                    .foregroundStyle(.secondary)

                Text(status.title)
                    .font(.headline)

                Spacer()

                Text("\(store.records(for: status).count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: Capsule())
            }
            .frame(height: 28)

            ScrollView {
                LazyVStack(spacing: 8) {
                    let records = store.records(for: status)
                    if records.isEmpty {
                        EmptyColumnHint()
                            .padding(.top, 24)
                    } else {
                        ForEach(records) { record in
                            BugCardView(
                                record: record,
                                isSelected: store.selectedRecordID == record.id
                            )
                            .onTapGesture {
                                store.selectedRecordID = record.id
                            }
                            .contextMenu {
                                ForEach(BoardStatus.allCases.filter { $0 != record.status }) { target in
                                    Button {
                                        store.move(record, to: target)
                                    } label: {
                                        Label(target.title, systemImage: target.symbolName)
                                    }
                                }

                                Divider()

                                Button(role: .destructive) {
                                    store.delete(record)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .padding(10)
        .frame(width: 286)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct BugCardView: View {
    let record: BugRecord
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(severityColor)
                    .frame(width: 8, height: 8)
                    .padding(.top, 5)

                Text(record.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !record.summary.isEmpty {
                Text(record.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            HStack(spacing: 8) {
                Label("\(record.attachments.count)", systemImage: "paperclip")

                if !record.affectedModule.isEmpty {
                    Label(record.affectedModule, systemImage: "square.grid.2x2")
                        .lineLimit(1)
                }

                Spacer()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            HStack {
                AIStateBadge(state: record.aiState)

                Spacer()

                Text(record.severity.title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(severityColor)
            }
        }
        .padding(10)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        }
    }

    private var cardBackground: AnyShapeStyle {
        isSelected ? AnyShapeStyle(Color.accentColor.opacity(0.14)) : AnyShapeStyle(.background)
    }

    private var severityColor: Color {
        switch record.severity {
        case .low: .secondary
        case .medium: .blue
        case .high: .orange
        case .critical: .red
        }
    }
}

private struct AIStateBadge: View {
    let state: AIExtractionState

    var body: some View {
        HStack(spacing: 4) {
            if state == .extracting {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.65)
            } else {
                Image(systemName: symbolName)
            }

            Text(state.title)
        }
        .font(.caption2)
        .foregroundStyle(tint)
    }

    private var symbolName: String {
        switch state {
        case .notConfigured: "key"
        case .noImages: "video"
        case .ready: "sparkles"
        case .extracting: "sparkles"
        case .extracted: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var tint: Color {
        switch state {
        case .notConfigured, .noImages: .secondary
        case .ready, .extracting: .blue
        case .extracted: .green
        case .failed: .red
        }
    }
}

private struct EmptyColumnHint: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "tray")
                .font(.title3)
            Text("暂无记录")
                .font(.caption)
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }
}
