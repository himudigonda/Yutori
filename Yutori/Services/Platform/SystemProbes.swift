import AppKit
import CoreAudio
import CoreMediaIO

enum MicrophoneActivity {
  // CoreSpeech listens for "Hey Siri" on its own, which is not a call.
  nonisolated private static let alwaysListeningMarker = "/CoreSpeech.framework/"

  static func isAnyInputRunning() -> Bool {
    processObjects().contains { process in
      value(kAudioProcessPropertyIsRunningInput, of: process) != 0
        && countsAsCall(executablePath: executablePath(of: pid_t(value(kAudioProcessPropertyPID, of: process))))
    }
  }

  nonisolated static func countsAsCall(executablePath: String?) -> Bool {
    !(executablePath?.contains(alwaysListeningMarker) ?? false)
  }

  private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
  }

  private static func processObjects() -> [AudioObjectID] {
    var list = address(kAudioHardwarePropertyProcessObjectList)
    var byteCount: UInt32 = 0
    let system = AudioObjectID(kAudioObjectSystemObject)
    guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &byteCount) == noErr, byteCount > 0 else {
      return []
    }
    var processes = [AudioObjectID](repeating: 0, count: Int(byteCount) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(system, &list, 0, nil, &byteCount, &processes) == noErr else { return [] }
    return processes
  }

  private static func value(_ selector: AudioObjectPropertySelector, of object: AudioObjectID) -> UInt32 {
    var property = address(selector)
    var result: UInt32 = 0
    var byteCount = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(object, &property, 0, nil, &byteCount, &result)
    return status == noErr ? result : 0
  }

  private static func executablePath(of processID: pid_t) -> String? {
    var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
    let length = proc_pidpath(processID, &buffer, UInt32(buffer.count))
    guard length > 0 else { return nil }
    return String(bytes: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, encoding: .utf8)
  }
}

enum CameraActivity {
  static func isAnyCameraRunning() -> Bool {
    devices().contains(where: isRunning)
  }

  private static func address(_ selector: Int) -> CMIOObjectPropertyAddress {
    CMIOObjectPropertyAddress(
      mSelector: CMIOObjectPropertySelector(selector),
      mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
      mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
  }

  private static func devices() -> [CMIOObjectID] {
    var list = address(kCMIOHardwarePropertyDevices)
    var byteCount: UInt32 = 0
    let system = CMIOObjectID(kCMIOObjectSystemObject)
    guard CMIOObjectGetPropertyDataSize(system, &list, 0, nil, &byteCount) == 0, byteCount > 0 else { return [] }
    var devices = [CMIOObjectID](repeating: 0, count: Int(byteCount) / MemoryLayout<CMIOObjectID>.size)
    var used: UInt32 = 0
    guard CMIOObjectGetPropertyData(system, &list, 0, nil, byteCount, &used, &devices) == 0 else { return [] }
    return devices
  }

  private static func isRunning(_ device: CMIOObjectID) -> Bool {
    var property = address(kCMIODevicePropertyDeviceIsRunningSomewhere)
    var running: UInt32 = 0
    var used: UInt32 = 0
    let byteCount = UInt32(MemoryLayout<UInt32>.size)
    let status = CMIOObjectGetPropertyData(device, &property, 0, nil, byteCount, &used, &running)
    return status == 0 && running != 0
  }
}

enum FullscreenDetector {
  @MainActor
  static func hasFullscreenWindow(ownedBy pid: pid_t) -> Bool {
    let screens = NSScreen.screens.map { (frame: $0.frame, topInset: $0.safeAreaInsets.top) }
    guard let primaryHeight = screens.first?.frame.height,
      let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    else { return false }
    return windows.contains { window in
      guard (window[kCGWindowOwnerPID as String] as? pid_t) == pid,
        (window[kCGWindowLayer as String] as? Int) == 0,
        let boundsDictionary = window[kCGWindowBounds as String] as? NSDictionary,
        let bounds = CGRect(dictionaryRepresentation: boundsDictionary)
      else { return false }
      return screens.contains {
        matches(bounds, screenFrame: $0.frame, primaryHeight: primaryHeight, topInset: $0.topInset)
      }
    }
  }

  nonisolated static func matches(
    _ bounds: CGRect, screenFrame: CGRect, primaryHeight: CGFloat, topInset: CGFloat = 0
  ) -> Bool {
    let full = CGRect(
      x: screenFrame.minX, y: primaryHeight - screenFrame.maxY, width: screenFrame.width, height: screenFrame.height)
    if covers(bounds, full, tolerance: 1) { return true }
    // A maximized window starts one point lower than a fullscreen one below the notch, so this match is exact.
    return topInset > 0
      && covers(bounds, full.divided(atDistance: topInset, from: .minYEdge).remainder, tolerance: 0.5)
  }

  nonisolated private static func covers(_ bounds: CGRect, _ target: CGRect, tolerance: CGFloat) -> Bool {
    abs(bounds.minX - target.minX) <= tolerance && abs(bounds.minY - target.minY) <= tolerance
      && abs(bounds.width - target.width) <= tolerance && abs(bounds.height - target.height) <= tolerance
  }
}
