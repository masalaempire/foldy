import Darwin
import Foundation

// Swap whole bundles on the same volume. Rebuilding must never truncate
// an executable that is currently mapped by a running copy of Foldy.
let source = CommandLine.arguments[1]
let target = CommandLine.arguments[2]
if FileManager.default.fileExists(atPath: target) {
  guard renamex_np(source, target, UInt32(RENAME_SWAP)) == 0 else {
    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
  }
  let previous = ".build/bundle/previous-" + UUID().uuidString
  try FileManager.default.moveItem(atPath: source, toPath: previous)
} else {
  try FileManager.default.moveItem(atPath: source, toPath: target)
}
