import Foundation

public enum ByteSizeParseError: Error, LocalizedError, Sendable {
    case invalidFormat(String)
    case nonPositive(String)

    public var errorDescription: String? {
        switch self {
        case .invalidFormat(let raw):
            return L("无法解析目标大小 '{0}'。示例格式：500KB、1.5MB、200K、512000B。", raw)
        case .nonPositive(let raw):
            return L("目标大小必须大于 0：'{0}'。", raw)
        }
    }
}

/// Parses human-readable byte size strings such as "500KB", "1.5MB", "200k", "512000B", or "512000".
public enum ByteSizeParser {
    public static func parse(_ raw: String) throws -> Int {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ByteSizeParseError.invalidFormat(raw)
        }

        // Split numeric prefix and optional unit suffix
        let normalized = trimmed.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: ",", with: "")
        var numPart = ""
        var unitPart = ""
        var seenDecimal = false
        var inUnit = false

        for ch in normalized {
            if !inUnit {
                if ch.isASCII && ch.isNumber {
                    numPart.append(ch)
                } else if ch == "." && !seenDecimal {
                    seenDecimal = true
                    numPart.append(ch)
                } else if ch.isWhitespace {
                    if !numPart.isEmpty { inUnit = true }
                } else {
                    inUnit = true
                    unitPart.append(ch)
                }
            } else if !ch.isWhitespace {
                unitPart.append(ch)
            }
        }

        guard let value = Double(numPart) else {
            throw ByteSizeParseError.invalidFormat(raw)
        }
        guard value > 0 else {
            throw ByteSizeParseError.nonPositive(raw)
        }

        let multiplier: Double
        switch unitPart.lowercased() {
        case "", "b", "byte", "bytes":
            multiplier = 1.0
        case "k", "kb", "kib":
            multiplier = 1024.0
        case "m", "mb", "mib":
            multiplier = 1024.0 * 1024.0
        case "g", "gb", "gib":
            multiplier = 1024.0 * 1024.0 * 1024.0
        default:
            throw ByteSizeParseError.invalidFormat(raw)
        }

        guard let bytes = Int(exactly: (value * multiplier).rounded()) else {
            throw ByteSizeParseError.invalidFormat(raw)
        }
        guard bytes > 0 else {
            throw ByteSizeParseError.nonPositive(raw)
        }
        return bytes
    }

    public static func format(_ bytes: Int) -> String {
        if bytes < 1024 {
            return "\(bytes) B"
        }
        let kb = Double(bytes) / 1024.0
        if kb < 1024.0 {
            return kb >= 100 ? String(format: "%.0f KB", kb) : String(format: "%.1f KB", kb)
        }
        let mb = kb / 1024.0
        return String(format: "%.2f MB", mb)
    }
}
