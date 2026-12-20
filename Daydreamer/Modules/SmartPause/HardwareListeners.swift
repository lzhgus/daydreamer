import Foundation
import CoreAudio
import CoreMediaIO

/// A CoreAudio or CoreMediaIO object property to listen to.
struct HardwareProperty: Hashable {
    let object: UInt32
    let selector: UInt32
    var scope: UInt32 = kAudioObjectPropertyScopeGlobal
}

/// Calls back on the main queue when any watched hardware property changes.
///
/// Listeners are never removed: Swift wraps a closure in a new block on every call, so
/// `AudioObjectRemovePropertyListenerBlock` reports success but the listener keeps firing.
/// Instead each one is added once and muted while disabled. They go away with their object.
final class HardwareListeners {
    /// Adds a listener that calls the closure on the main queue. Returns whether it succeeded.
    typealias Register = (HardwareProperty, @escaping () -> Void) -> Bool

    var isEnabled = false
    private let register: Register
    private let onChange: () -> Void
    private var registered = Set<HardwareProperty>()
    private var isCallbackPending = false

    init(register: @escaping Register, onChange: @escaping () -> Void) {
        self.register = register
        self.onChange = onChange
    }

    /// Set the properties to watch. Leave one out only when its object is gone: since listeners
    /// can't be removed, adding it back later would register a second one.
    func watch(_ properties: Set<HardwareProperty>) {
        registered.formIntersection(properties) // forget objects that are gone; their IDs can be reused
        for property in properties.subtracting(registered) where register(property, { [weak self] in self?.propertyChanged() }) {
            registered.insert(property)
        }
    }

    /// One event often changes several properties, so wait briefly for all of them to settle.
    private func propertyChanged() {
        guard isEnabled, !isCallbackPending else { return }
        isCallbackPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self else { return }
            self.isCallbackPending = false
            if self.isEnabled { self.onChange() }
        }
    }

    static let coreAudio: Register = { property, handler in
        var address = AudioObjectPropertyAddress(
            mSelector: property.selector, mScope: property.scope, mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectAddPropertyListenerBlock(property.object, &address, .main) { _, _ in handler() } == noErr
    }

    static let coreMediaIO: Register = { property, handler in
        var address = CMIOObjectPropertyAddress(
            mSelector: property.selector, mScope: property.scope,
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        return CMIOObjectAddPropertyListenerBlock(property.object, &address, .main) { _, _ in handler() } == noErr
    }
}
