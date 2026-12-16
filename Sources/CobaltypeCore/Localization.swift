import Foundation

/// Interface language only. File contents, Vision detection rules, command names
/// and protocol identifiers never pass through the translation table.
public enum CobaltypeLanguage: String, CaseIterable, Sendable {
    case system
    case simplified = "zh-Hans"
    case traditional = "zh-Hant"
    case english = "en"
    case japanese = "ja"

    public static let preferenceKey = "CobaltypeLanguage"
    public var name: String {
        switch self {
        case .system: L("跟随系统")
        case .simplified: "简体中文"
        case .traditional: "繁體中文"
        case .english: "English"
        case .japanese: "日本語"
        }
    }

    public static func resolve(_ identifiers: [String]) -> Self {
        for tag in identifiers {
            let parts = tag.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" })
            switch parts.first {
            case "zh":
                if parts.contains("hans") { return .simplified }
                return parts.contains(where: { ["hant", "tw", "hk", "mo"].contains($0) }) ? .traditional : .simplified
            case "en": return .english
            case "ja": return .japanese
            default: continue
            }
        }
        return .english
    }

    private static let preferred = resolve(Locale.preferredLanguages)
    private static let environment = ProcessInfo.processInfo.environment["COBALTYPE_LANG"]

    public static var current: Self {
        let setting = UserDefaults.standard.string(forKey: preferenceKey) ?? environment ?? "system"
        let choice = Self(rawValue: setting) ?? .system
        return choice == .system ? preferred : choice
    }

    /// Process-local override for the CLI, inherited by blocking GCD operations.
    public static func useForProcess(_ language: Self) {
        let defaults = UserDefaults.standard
        var domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        domain[preferenceKey] = language.rawValue
        defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
    }

    static let catalogs: [Self: [String: String]] = {
        var tables = [Self: [String: String]]()
        // A packaged macOS app stores the SwiftPM bundle inside Contents/Resources.
        let packaged = Bundle.main.resourceURL?.appendingPathComponent("Cobaltype_CobaltypeCore.bundle")
        let resources = packaged.flatMap(Bundle.init(url:)) ?? Bundle.module
        for language in allCases where language != .system {
            guard let url = resources.url(forResource: "Localizable", withExtension: "strings",
                                          subdirectory: language.rawValue.lowercased() + ".lproj"),
                  let data = try? Data(contentsOf: url),
                  let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
            else { continue }
            tables[language] = table
        }
        return tables
    }()

    public func text(_ key: String, arguments: [String] = []) -> String {
        let template = Self.catalogs[self == .system ? Self.preferred : self]?[key] ?? key
        guard !arguments.isEmpty else { return template }
        // Scan only the template so braces in filenames or user input stay literal.
        var rest = template[...]
        var result = ""
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            result += rest[..<open]
            if let index = Int(rest[rest.index(after: open)..<close]), arguments.indices.contains(index) {
                result += arguments[index]
            } else {
                result += rest[open...close]
            }
            rest = rest[rest.index(after: close)...]
        }
        return result + rest
    }
}

public func L(_ key: String, _ arguments: Any...) -> String {
    CobaltypeLanguage.current.text(key, arguments: arguments.map { String(describing: $0) })
}
