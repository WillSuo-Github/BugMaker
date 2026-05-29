import AppKit
import SwiftUI

@main
struct BugMakerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = BugBoardStore()

    var body: some Scene {
        WindowGroup("BugMaker", id: "main") {
            ContentView(store: store)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("新建 Bug") {
                    store.createEmptyBug()
                }
                .keyboardShortcut("n", modifiers: [.command])

                Button("交互式截图") {
                    store.captureScreenshot()
                }
                .keyboardShortcut("2", modifiers: [.command, .shift])

                Button("区域录屏") {
                    store.recordScreenArea()
                }
                .keyboardShortcut("3", modifiers: [.command, .shift])

                Button("导入附件") {
                    store.importAttachmentsWithPanel()
                }
                .keyboardShortcut("i", modifiers: [.command])
            }

            CommandMenu("AI") {
                Button("提取当前 Bug") {
                    store.extractSelectedBug()
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(store.selectedRecordID == nil)
            }
        }

        Settings {
            SettingsView(settings: store.settings)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
