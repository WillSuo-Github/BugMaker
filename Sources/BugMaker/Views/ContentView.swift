import SwiftUI

struct ContentView: View {
    @Bindable var store: BugBoardStore

    var body: some View {
        NavigationSplitView {
            SidebarView(store: store)
        } detail: {
            HSplitView {
                BoardView(store: store)
                    .frame(minWidth: 620)

                detailPane
                    .frame(minWidth: 360, idealWidth: 420, maxWidth: 520)
            }
        }
        .searchable(text: $store.searchText, placement: .toolbar, prompt: "搜索 bug、模块或描述")
        .toolbar {
            ToolbarItemGroup {
                Button {
                    store.createEmptyBug()
                } label: {
                    Label("新建", systemImage: "plus")
                }
                .help("新建 Bug")

                Button {
                    store.captureScreenshot()
                } label: {
                    Label("截图", systemImage: "camera.viewfinder")
                }
                .help("交互式截图")

                Button {
                    store.recordScreenArea()
                } label: {
                    Label("录屏", systemImage: "record.circle")
                }
                .help("区域录屏，视频只作为附件保存")

                Button {
                    store.importAttachmentsWithPanel()
                } label: {
                    Label("导入", systemImage: "paperclip")
                }
                .help("导入截图、图片或录屏")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.extractSelectedBug()
                } label: {
                    Label("AI 提取", systemImage: "wand.and.stars")
                }
                .disabled(store.selectedRecordID == nil || !store.settings.isReady)
                .help(store.settings.isReady ? "从当前 Bug 的图片附件提取描述" : "先在设置中填写 API Key")

                SettingsLink {
                    Label("设置", systemImage: "gearshape")
                }
            }
        }
        .alert("操作失败", isPresented: errorPresented) {
            Button("好") {
                store.lastErrorMessage = nil
            }
        } message: {
            Text(store.lastErrorMessage ?? "")
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        if let index = selectedRecordIndex {
            BugDetailView(record: $store.records[index], store: store)
        } else {
            EmptyDetailView()
        }
    }

    private var selectedRecordIndex: Int? {
        guard let selectedRecordID = store.selectedRecordID else {
            return nil
        }

        return store.records.firstIndex { $0.id == selectedRecordID }
    }

    private var errorPresented: Binding<Bool> {
        Binding {
            store.lastErrorMessage != nil
        } set: { presented in
            if !presented {
                store.lastErrorMessage = nil
            }
        }
    }
}

private struct EmptyDetailView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sidebar.right")
                .font(.system(size: 32))
                .foregroundStyle(.secondary)
            Text("选择一条 Bug")
                .font(.headline)
            Text("右侧会显示 AI 草稿、附件和可编辑字段。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
