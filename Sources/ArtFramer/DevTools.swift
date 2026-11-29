import AppKit

/// Development tools, enabled through environment variables (no effect otherwise):
///   ARTFRAMER_DUMP_MENUS=1        prints the menu bar (after simulating menu opening)
///   ARTFRAMER_SNAPSHOT=path.png   saves a snapshot of the window
///   ARTFRAMER_APPEARANCE=light|dark forces the appearance
///   ARTFRAMER_WINDOW_SIZE=1200x800 resizes the window (points) before the snapshot
///   ARTFRAMER_SNAPSHOT_SCROLLS=1  also saves the content of each scroll view
///   ARTFRAMER_DUMP_VIEWS=1        prints the window's view hierarchy
/// Example: ARTFRAMER_SNAPSHOT=/tmp/ui.png .build/release/ArtFramer image.jpg
@MainActor
enum DevTools {
    static func runIfRequested() {
        let env = ProcessInfo.processInfo.environment
        switch env["ARTFRAMER_APPEARANCE"] {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        guard env["ARTFRAMER_DUMP_MENUS"] != nil || env["ARTFRAMER_SNAPSHOT"] != nil else { return }
        if let size = env["ARTFRAMER_WINDOW_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                MainActor.assumeIsolated {
                    NSApp.windows.first { $0.isVisible && $0.contentView != nil }?
                        .setFrame(NSRect(x: 100, y: 100, width: size[0], height: size[1]), display: true)
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                if env["ARTFRAMER_DUMP_MENUS"] != nil { dumpMenus() }
                if let path = env["ARTFRAMER_SNAPSHOT"] { snapshot(to: path) }
            }
        }
    }

    private static func dumpMenus() {
        guard let main = NSApp.mainMenu else { return }
        // Simulate opening the menus so that macOS injects its items.
        for item in main.items {
            guard let sub = item.submenu else { continue }
            sub.delegate?.menuNeedsUpdate?(sub)
            sub.delegate?.menuWillOpen?(sub)
            sub.update()
        }
        MenuCleaner.clean()
        func dump(_ menu: NSMenu, _ indent: String) {
            for item in menu.items {
                let action = item.action.map { NSStringFromSelector($0) } ?? "-"
                let shortcut = item.keyEquivalent.isEmpty ? "" : " ⌘\(item.keyEquivalent)"
                print("\(indent)\(item.isSeparatorItem ? "----" : item.title)\(shortcut)  [\(action)]")
                if let sub = item.submenu { dump(sub, indent + "    ") }
            }
        }
        dump(main, "")
        fflush(stdout)
    }

    private static func snapshot(to path: String) {
        let env = ProcessInfo.processInfo.environment
        let window = NSApp.windows
            .filter { $0.isVisible && $0.contentView != nil }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        guard let view = window?.contentView?.superview ?? window?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            print("snapshot failed: no visible window (\(NSApp.windows.map { "\($0.className) \($0.isVisible)" }))")
            fflush(stdout)
            return
        }
        if let window {
            print("window frame: \(window.frame), full screen: \(window.styleMask.contains(.fullScreen))")
        }
        if env["ARTFRAMER_DUMP_VIEWS"] != nil {
            func dump(_ v: NSView, _ indent: String) {
                print("\(indent)\(type(of: v)) \(v.frame) hidden=\(v.isHidden) alpha=\(v.alphaValue)")
                if indent.count < 24 { v.subviews.forEach { dump($0, indent + "  ") } }
            }
            dump(view, "")
        }
        // Scroll views under the toolbar use a glass backdrop that caching cannot render:
        // their documents are captured separately (…-scrollN.png).
        if env["ARTFRAMER_SNAPSHOT_SCROLLS"] != nil {
            var scrolls: [NSScrollView] = []
            func collect(_ v: NSView) {
                if let s = v as? NSScrollView { scrolls.append(s) }
                v.subviews.forEach(collect)
            }
            collect(view)
            for (index, scroll) in scrolls.enumerated() {
                guard let doc = scroll.documentView,
                      let docRep = doc.bitmapImageRepForCachingDisplay(in: doc.bounds) else { continue }
                doc.cacheDisplay(in: doc.bounds, to: docRep)
                let docPath = path.replacingOccurrences(of: ".png", with: "-scroll\(index).png")
                try? docRep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: docPath))
            }
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        print("snapshot: \(path)")
        fflush(stdout)
    }
}
