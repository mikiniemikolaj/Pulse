import Carbon.HIToolbox
import Foundation
import Observation

@MainActor @Observable
final class HotKey {
    static let label = "⌃⌥P"
    private static let key = "hotKeyEnabled"

    var isEnabled = UserDefaults.standard.object(forKey: key) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.key)
            update()
        }
    }
    private(set) var isUnavailable = false

    @ObservationIgnored private var registration: EventHotKeyRef?
    @ObservationIgnored private var onPress: (() -> Void)?

    func start(onPress: @escaping () -> Void) {
        self.onPress = onPress
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue().onPress?() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
        update()
    }

    private func update() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        isUnavailable = false
        guard isEnabled else { return }
        let id = EventHotKeyID(signature: 0x50554C53, id: 1)
        let status = RegisterEventHotKey(
            UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &registration
        )
        isUnavailable = status != noErr
    }
}
