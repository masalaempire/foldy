import Foundation
import IOKit.hid

/// A single nonexclusive connection to the built-in Apple hinge sensor.
/// The device's feature report is undocumented and may be absent on some Macs.
final class LidSensor {
  private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
  private var device: IOHIDDevice?

  init() {
    let match = [
      kIOHIDVendorIDKey: 0x05ac, kIOHIDDeviceUsagePageKey: 32,
      kIOHIDDeviceUsageKey: 138,
    ]
    IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
    IOHIDManagerOpen(manager, 0)
  }

  func read() -> Double? {
    if device == nil {
      let sensors = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>
      guard let found = sensors?.first, IOHIDDeviceOpen(found, 0) == kIOReturnSuccess else {
        return nil
      }
      device = found
    }
    guard let device else { return nil }
    var bytes = [UInt8](repeating: 0, count: 8)
    var count = bytes.count
    let status = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 1, &bytes, &count)
    guard status == kIOReturnSuccess, count >= 3, bytes[0] == 1 else {
      IOHIDDeviceClose(device, 0)
      self.device = nil
      return nil
    }
    let angle = Int(bytes[1]) + Int(bytes[2]) * 256
    return (0...180).contains(angle) ? Double(angle) : nil
  }

  deinit {
    if let device { IOHIDDeviceClose(device, 0) }
    IOHIDManagerClose(manager, 0)
  }
}
