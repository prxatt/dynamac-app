import AppKit

/// A menu item payload that keeps its closure alive for as long as the item exists.
final class ShelfMenuAction: NSObject {
    let run: @MainActor () -> Void
    init(_ run: @escaping @MainActor () -> Void) { self.run = run }
}

/// The single target for every item in a Shelf context menu.
@MainActor
final class ShelfMenuTarget: NSObject {
    @objc func fire(_ sender: NSMenuItem) {
        (sender.representedObject as? ShelfMenuAction)?.run()
    }
}

extension NSMenu {
    @MainActor
    @discardableResult
    func addShelfItem(
        _ title: String, target: ShelfMenuTarget, alternate: Bool = false,
        enabled: Bool = true, icon: NSImage? = nil, run: @escaping @MainActor () -> Void
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(ShelfMenuTarget.fire(_:)), keyEquivalent: "")
        item.target = target
        item.representedObject = ShelfMenuAction(run)
        item.isEnabled = enabled
        item.image = icon
        if alternate {
            item.isAlternate = true
            item.keyEquivalentModifierMask = .option
        }
        addItem(item)
        return item
    }
}
