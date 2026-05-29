import SwiftUI

struct SidebarView: View {
    @Bindable var store: BugBoardStore

    var body: some View {
        List(selection: $store.focusedStatus) {
            Section("看板") {
                Label {
                    HStack {
                        Text("全部")
                        Spacer()
                        Text("\(store.records.count)")
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "rectangle.3.group")
                }
                .tag(BoardStatus?.none)

                ForEach(BoardStatus.allCases) { status in
                    Label {
                        HStack {
                            Text(status.title)
                            Spacer()
                            Text("\(store.count(for: status))")
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: status.symbolName)
                    }
                    .tag(Optional(status))
                }
            }

            Section("AI") {
                HStack {
                    Image(systemName: store.settings.isReady ? "checkmark.seal" : "exclamationmark.triangle")
                        .foregroundStyle(store.settings.isReady ? .green : .orange)
                    Text(store.settings.isReady ? "服务已配置" : "等待 API Key")
                }
                .font(.callout)

                Toggle("导入后自动提取", isOn: $store.settings.autoExtractOnImport)
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 280)
    }
}
