import Carbon

@MainActor final class AppHotKeys {
    enum Action: UInt32, CaseIterable {
        case creation = 3
        case notionForm = 4
        case cardToaster = 5
    }
    private static let signature: OSType = 0x4C4E4F54
    private var handler: EventHandlerRef?
    private var registrations: [Action: (shortcut: AppShortcut, reference: EventHotKeyRef)] = [:]
    var perform: ((Action) -> Void)?

    func start() {
        guard handler == nil else { return }
        let types = [kEventHotKeyPressed].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr else { return status }
            let keys = Unmanaged<AppHotKeys>.fromOpaque(context).takeUnretainedValue()
            return MainActor.assumeIsolated { keys.handle(id) }
        }, types.count, types, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult
    func register(_ shortcut: AppShortcut?, for action: Action) -> Bool {
        if let existing = registrations[action], existing.shortcut.usesSameKeys(as: shortcut) { return true }
        if let old = registrations.removeValue(forKey: action) { UnregisterEventHotKey(old.reference) }
        guard let shortcut else { return true }
        guard handler != nil else { return false }
        var reference: EventHotKeyRef?
        let result = RegisterEventHotKey(shortcut.key, shortcut.modifiers, EventHotKeyID(signature: Self.signature, id: action.rawValue), GetApplicationEventTarget(), 0, &reference)
        guard result == noErr, let reference else { return false }
        registrations[action] = (shortcut, reference)
        return true
    }

    func stop() {
        for action in Action.allCases { register(nil, for: action) }
        if let handler { RemoveEventHandler(handler); self.handler = nil }
    }

    private func handle(_ id: EventHotKeyID) -> OSStatus {
        guard id.signature == Self.signature, let action = Action(rawValue: id.id), registrations[action] != nil else { return OSStatus(eventNotHandledErr) }
        perform?(action)
        return noErr
    }
}
