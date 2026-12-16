import Foundation
import Testing
@testable import CobaltypeCore

@Suite("Cobaltype localization")
struct LocalizationTests {
    @Test("The four catalogs contain matching keys, arguments and format specifiers")
    func catalogParity() throws {
        let catalogs = CobaltypeLanguage.catalogs
        let source = try #require(catalogs[.simplified])
        #expect(source.count >= 1051)
        let pattern = try NSRegularExpression(pattern: #"\{[0-9]+\}|%[.0-9]*[fd@%]"#)
        func tokens(_ value: String) -> [String] {
            let s = value as NSString
            return pattern.matches(in: value, range: NSRange(location: 0, length: s.length))
                .map { s.substring(with: $0.range) }
        }
        for language in CobaltypeLanguage.allCases where language != .system {
            let table = try #require(catalogs[language])
            #expect(Set(table.keys) == Set(source.keys))
            for (key, value) in table {
                let actual = tokens(value)
                let expected = tokens(key)
                #expect(!value.isEmpty)
                #expect(actual.filter { $0.hasPrefix("%") } == expected.filter { $0.hasPrefix("%") }, "\(language): \(key)")
                #expect(actual.sorted() == expected.sorted(), "\(language): \(key)")
                #expect(value.hasSuffix("\n") == key.hasSuffix("\n"))
            }
        }
        #expect(catalogs[.english]?["图片压缩"] == "Compress")
        #expect(catalogs[.japanese]?["图片压缩"] == "画像圧縮")
        #expect(catalogs[.traditional]?["图片压缩"] == "圖片壓縮")
    }

    @Test("Resolve script and region variants in preferred order")
    func languageResolution() {
        #expect(CobaltypeLanguage.resolve(["zh_TW"]) == .traditional)
        #expect(CobaltypeLanguage.resolve(["zh-HK"]) == .traditional)
        #expect(CobaltypeLanguage.resolve(["zh-Hans-HK"]) == .simplified)
        #expect(CobaltypeLanguage.resolve(["fr-FR", "ja-JP", "en"]) == .japanese)
        #expect(CobaltypeLanguage.resolve(["fr"]) == .english)
    }

    @Test("Filenames and user text containing placeholders remain literal")
    func safeInterpolation() {
        let text = CobaltypeLanguage.english.text("已导出 {0}（{1}）", arguments: ["{1} %d 图.png", "21 KB"])
        #expect(text == "Exported {1} %d 图.png (21 KB)")
    }
}
