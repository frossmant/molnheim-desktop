#if os(macOS)
import AppKit
import SwiftUI
import WebKit

@MainActor
final class ConsoleWindows: NSObject, NSWindowDelegate, ObservableObject {
    static let shared = ConsoleWindows()
    func isOpen(_ url: URL) -> Bool { windows[url] != nil }
    @Published private var windows: [URL:NSWindow] = [:]

    func open(_ target: ConsoleTarget, cookies: WKWebsiteDataStore) {
        if let existing = windows[target.url] {
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let window = NSWindow(contentRect: NSRect(x:0,y:0,width:1080,height:740),
                              styleMask:[.titled,.closable,.miniaturizable,.resizable],
                              backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.tabbingMode = .disallowed
        window.collectionBehavior = [.fullScreenPrimary]
        window.title = target.name + " — " + (target.url.host ?? "Console")
        window.contentView = NSHostingView(rootView: ConsoleView(target:target,cookies:cookies))
        window.contentMinSize = NSSize(width:520,height:320)
        window.setContentSize(NSSize(width:1080,height:740))
        window.center()
        let offset = CGFloat(windows.count % 6) * 22
        window.setFrameOrigin(NSPoint(x:window.frame.minX + offset,y:window.frame.minY - offset))
        window.delegate = self
        windows[target.url] = window
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windows = windows.filter { $0.value !== window }
        window.contentView = nil
    }

    func closeAll() {
        for window in Array(windows.values) { window.close() }
    }
}
#endif
