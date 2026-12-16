import CobaltypeCore
import AppKit
import SwiftUI

extension CobaltypeLanguage {
    static var menuTitle: String {
        let title = L("语言")
        return title == "Language" ? title : title + " / Language"
    }
}

@MainActor
final class CobaltypeAppDelegate: NSObject, NSApplicationDelegate {
    var onOpenURLs: (([URL]) -> Void)?
    private var pendingURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        flushPendingURLs()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if let handler = onOpenURLs {
            handler(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    func flushPendingURLs() {
        guard let handler = onOpenURLs, !pendingURLs.isEmpty else { return }
        let urls = pendingURLs
        pendingURLs.removeAll()
        handler(urls)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct CobaltypeApp: App {
    @NSApplicationDelegateAdaptor(CobaltypeAppDelegate.self) private var appDelegate
    @AppStorage(CobaltypeLanguage.preferenceKey) private var language = CobaltypeLanguage.system
    @State private var viewModel = WorkspaceViewModel()

    var body: some Scene {
        WindowGroup {
            MainWindowView(viewModel: viewModel)
                .environment(\.locale, Locale(identifier: CobaltypeLanguage.current.rawValue))
                .id(language)
                .onChange(of: language) {
                    viewModel.platformCatalog = (try? PlatformPresetCatalog.loadEffective()) ?? .builtIn
                    if let recipe = Recipe.builtInTemplates.first(where: { $0.id == viewModel.activeRecipe.id }),
                       recipe.steps == viewModel.activeRecipe.steps {
                        viewModel.activeRecipe.name = recipe.name
                        viewModel.activeRecipe.description = recipe.description
                    }
                }
                .frame(minWidth: 960, minHeight: 620)
                .onAppear {
                    appDelegate.onOpenURLs = { urls in
                        viewModel.importURLs(urls)
                    }
                    appDelegate.flushPendingURLs()
                }
        }
        .defaultSize(width: 1220, height: 780)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appSettings) {
                Menu(CobaltypeLanguage.menuTitle) {
                    Picker(L("语言"), selection: $language) {
                        ForEach(CobaltypeLanguage.allCases, id: \.self) { choice in
                            Text(choice.name).tag(choice)
                        }
                    }
                    .pickerStyle(.inline)
                }
            }
            CommandGroup(replacing: .newItem) {
                Button(L("导入图片…")) {
                    viewModel.openFilePicker()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button(L("从剪贴板粘贴图片")) {
                    if let textView = NSApp.keyWindow?.firstResponder as? NSTextView {
                        textView.paste(nil)
                    } else {
                        viewModel.pasteFromClipboard()
                    }
                }
                .keyboardShortcut("v", modifiers: [.command, .shift])

                Divider()

                Button(L("导出当前图片…")) {
                    viewModel.exportSelectedImage()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(viewModel.selectedItem?.exportData(for: viewModel.activeModule) == nil)

                Button(L("批量导出全部…")) {
                    viewModel.exportAllImages()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(viewModel.completedCount == 0)
            }

            CommandGroup(after: .pasteboard) {
                Button(L("粘贴图片到队列")) {
                    if let textView = NSApp.keyWindow?.firstResponder as? NSTextView {
                        textView.paste(nil)
                    } else {
                        viewModel.pasteFromClipboard()
                    }
                }
                .keyboardShortcut("v", modifiers: .command)
            }

            CommandMenu(L("处理")) {
                Button(L("立即重新压缩")) {
                    viewModel.recompressAllNow()
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(viewModel.items.isEmpty)

                Button(L("复制处理后图片")) {
                    viewModel.copyCompressedToClipboard()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(viewModel.selectedItem?.exportData(for: viewModel.activeModule) == nil)

                Divider()

                Button(L("移除当前图片")) {
                    viewModel.removeSelectedItem()
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(viewModel.selectedItem == nil)
            }

            CommandMenu(L("画布视图")) {
                Button(L("适应窗口")) {
                    viewModel.zoomFit()
                }
                .keyboardShortcut("0", modifiers: .command)

                Button(L("实际像素 (100%)")) {
                    viewModel.zoomActualPixels()
                }
                .keyboardShortcut("1", modifiers: .command)

                Divider()

                Button(L("放大")) {
                    viewModel.zoomIn()
                }
                .keyboardShortcut("+", modifiers: .command)

                Button(L("缩小")) {
                    viewModel.zoomOut()
                }
                .keyboardShortcut("-", modifiers: .command)
            }
        }
    }
}
