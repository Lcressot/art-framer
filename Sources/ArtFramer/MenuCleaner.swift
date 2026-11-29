import AppKit

/// Removes from the menu bar the items automatically added by macOS or SwiftUI
/// that have no use in the app (Writing Tools, AutoFill, Dictation,
/// Emoji, tabs, full screen, window arrangement, Help…).
///
/// The app menu (About, Hide, Quit…) is left untouched. In the other menus, only the
/// app's own commands and a few useful standard commands are kept.
/// Since macOS and SwiftUI may reinsert items at any time (opening a menu,
/// rebuilding the commands), cleaning runs again whenever an item is added.
@MainActor
enum MenuCleaner {
    /// Standard commands that are kept (by selector).
    private static let keptActions: Set<String> = [
        "undo:", "redo:", "cut:", "copy:", "paste:", "delete:", "selectAll:",
        "performClose:", "performMiniaturize:",
        "menuAction:",  // commands declared by the app in SwiftUI
    ]

    private static var scheduled = false

    static func install() {
        // Items that macOS no longer adds at all when disabled here.
        NSWindow.allowsAutomaticWindowTabbing = false

        NotificationCenter.default.addObserver(
            forName: NSMenu.didAddItemNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { scheduleClean() }
        }
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { clean() }
        }
        scheduleClean()
    }

    private static func scheduleClean() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                scheduled = false
                clean()
            }
        }
    }

    static func clean() {
        guard let mainMenu = NSApp.mainMenu else { return }
        // Without designated Window and Help menus, macOS no longer injects its items there.
        NSApp.windowsMenu = nil
        NSApp.helpMenu = nil

        for (index, topItem) in mainMenu.items.enumerated().reversed() {
            guard index > 0, let menu = topItem.submenu else { continue }  // 0 = app menu
            for item in menu.items.reversed() where !shouldKeep(item) {
                menu.removeItem(item)
            }
            tidySeparators(menu)
            if menu.items.isEmpty { mainMenu.removeItem(topItem) }
        }
    }

    private static func shouldKeep(_ item: NSMenuItem) -> Bool {
        if item.isSeparatorItem { return true }
        if item.submenu != nil { return false }  // system submenus (Writing Tools, AutoFill…)
        guard let action = item.action else { return true }  // disabled app command
        return keptActions.contains(NSStringFromSelector(action))
    }

    /// Removes leading, trailing and duplicate separators.
    private static func tidySeparators(_ menu: NSMenu) {
        var previousWasSeparator = true
        for item in menu.items {
            if item.isSeparatorItem {
                if previousWasSeparator { menu.removeItem(item) } else { previousWasSeparator = true }
            } else {
                previousWasSeparator = false
            }
        }
        while let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
    }
}
