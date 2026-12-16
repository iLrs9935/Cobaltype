import Darwin
import Foundation

/// Publish an automatically named file without replacing another worker's output.
/// Staging in the same directory keeps the final rename atomic on macOS.
enum OutputWriter {
    static func write(_ data: Data, to destination: URL, replace: Bool = false) throws -> URL {
        if replace {
            try data.write(to: destination, options: .atomic)
            return destination
        }
        let directory = destination.deletingLastPathComponent()
        let staging = directory.appendingPathComponent(".cobaltype-\(UUID().uuidString).tmp")
        try data.write(to: staging, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: staging) }
        let base = destination.deletingPathExtension().lastPathComponent
        var candidate = destination
        var index = 1
        while renamex_np(staging.path, candidate.path, UInt32(RENAME_EXCL)) != 0 {
            let code = errno
            guard code == EEXIST else {
                throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
            }
            index += 1
            candidate = directory.appendingPathComponent("\(base)_\(index)").appendingPathExtension(destination.pathExtension)
        }
        return candidate
    }
}
