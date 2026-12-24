//
//  KeyboardShortcut+SwiftUI.swift
//  Dynamac — bridges recorded `KeyboardShortcuts` to SwiftUI key equivalents.
//

import Carbon.HIToolbox
import KeyboardShortcuts
import SwiftUI

extension View {
    /// Attaches the user's recorded shortcut for `name` as a SwiftUI key equivalent.
    /// Does nothing when no shortcut is recorded or it has no printable key.
    @ViewBuilder
    func keyboardShortcut(_ name: KeyboardShortcuts.Name) -> some View {
        if let shortcut = KeyboardShortcuts.Shortcut(name: name),
           let key = shortcut.toKeyEquivalent() {
            keyboardShortcut(key, modifiers: shortcut.toEventModifiers())
        } else {
            self
        }
    }
}

extension KeyboardShortcuts.Shortcut {
    /// The key as a SwiftUI `KeyEquivalent`, resolved through the current keyboard
    /// layout. Returns nil for dead keys and keys with no character.
    func toKeyEquivalent() -> KeyEquivalent? {
        let code = carbonKeyCode
        switch code {
        case kVK_Return, kVK_ANSI_KeypadEnter: return .return
        case kVK_Tab: return .tab
        case kVK_Space: return .space
        case kVK_Delete: return .delete
        case kVK_ForwardDelete: return .deleteForward
        case kVK_Escape: return .escape
        case kVK_LeftArrow: return .leftArrow
        case kVK_RightArrow: return .rightArrow
        case kVK_UpArrow: return .upArrow
        case kVK_DownArrow: return .downArrow
        case kVK_Home: return .home
        case kVK_End: return .end
        case kVK_PageUp: return .pageUp
        case kVK_PageDown: return .pageDown
        default: break
        }
        guard let character = Self.character(forKeyCode: UInt16(truncatingIfNeeded: code)) else {
            return nil
        }
        return KeyEquivalent(character)
    }

    func toEventModifiers() -> SwiftUI.EventModifiers {
        var result: SwiftUI.EventModifiers = []
        if modifiers.contains(.command) { result.insert(.command) }
        if modifiers.contains(.control) { result.insert(.control) }
        if modifiers.contains(.option) { result.insert(.option) }
        if modifiers.contains(.shift) { result.insert(.shift) }
        if modifiers.contains(.capsLock) { result.insert(.capsLock) }
        if modifiers.contains(.numericPad) { result.insert(.numericPad) }
        return result
    }

    private static func character(forKeyCode keyCode: UInt16) -> Character? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }
        let layoutData = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(layoutData) else { return nil }

        return bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            var deadKeyState: UInt32 = 0
            var length = 0
            var buffer = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(
                layout,
                keyCode,
                UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()),
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                buffer.count,
                &length,
                &buffer
            )
            guard status == noErr, deadKeyState == 0, length > 0 else { return nil }
            let text = String(utf16CodeUnits: buffer, count: length).lowercased()
            return text.first
        }
    }
}
