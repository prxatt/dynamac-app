import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    // The string keys are stored shortcut identifiers: do not rename them.
    static let toggleSneakPeek = Self("toggleSneakPeek", default: .init(.h, modifiers: [.command, .shift]))
    static let toggleNotchOpen = Self("toggleNotchOpen", default: .init(.i, modifiers: [.command, .shift]))
}
