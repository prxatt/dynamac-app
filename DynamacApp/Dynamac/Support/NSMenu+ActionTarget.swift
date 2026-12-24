import AppKit
import ObjectiveC

private nonisolated(unsafe) var actionTargetKey: UInt8 = 0

extension NSMenu {
    /// Menu items hold their target weakly, so park the target on the menu itself.
    /// It lives exactly as long as the menu does; calling again replaces the old one.
    func retainActionTarget(_ target: AnyObject) {
        objc_setAssociatedObject(self, &actionTargetKey, target, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}
