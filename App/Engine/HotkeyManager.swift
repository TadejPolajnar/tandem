import Carbon
import Foundation

final class HotkeyManager {
  static let digitKeyCodes: [Int: UInt32] = [1: 18, 2: 19, 3: 20, 4: 21, 5: 23, 6: 22, 7: 26, 8: 28, 9: 25]
  static let signature: OSType = 0x544E444D

  private var handlers: [UInt32: () -> Void] = [:]
  private var registered: [UInt32: EventHotKeyRef] = [:]
  private var eventHandler: EventHandlerRef?

  init() {
    var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let callback: EventHandlerUPP = { _, event, userData in
      guard let userData, let event else { return noErr }
      var hotKeyID = EventHotKeyID()
      GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
      let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
      manager.handlers[hotKeyID.id]?()
      return noErr
    }
    InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
  }

  /// Returns the digits whose registration the system refused.
  @discardableResult
  func setDigitShortcuts(_ digits: [Int: () -> Void]) -> [Int] {
    for (_, ref) in registered { UnregisterEventHotKey(ref) }
    registered.removeAll()
    handlers.removeAll()
    var failed: [Int] = []
    for (digit, handler) in digits.sorted(by: { $0.key < $1.key }) {
      guard let keyCode = Self.digitKeyCodes[digit] else { continue }
      let id = UInt32(digit)
      var ref: EventHotKeyRef?
      let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
      let modifiers = UInt32(optionKey | shiftKey)
      guard RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref) == noErr, let ref else {
        failed.append(digit)
        continue
      }
      registered[id] = ref
      handlers[id] = handler
    }
    return failed
  }
}
