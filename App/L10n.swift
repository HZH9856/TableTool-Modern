import Foundation
import CSVCore

/// English text is the lookup key and the fallback; translations live in <lang>.lproj/Localizable.strings.
func tr(_ key: String) -> String { NSLocalizedString(key, comment: "") }
func tr(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: NSLocalizedString(key, comment: ""), arguments: arguments)
}
extension CSVEncoding {
    var displayName: String { Bundle.main.localizedString(forKey: englishName, value: englishName, table: nil) }
    private var englishName: String {
        switch self {
        case .utf8: "Unicode (UTF-8)"
        case .macRoman: "Western (Mac OS Roman)"
        case .windows1252: "Western (Windows Latin 1)"
        case .gbk: "Chinese (GBK)"
        case .gb18030: "Chinese (GB18030)"
        case .isoLatin2: "Central European (ISO Latin 2)"
        case .windows1250: "Central European (Windows Latin 2)"
        case .windows1251: "Cyrillic (Windows)"
        case .windows1253: "Greek (Windows)"
        case .windows1254: "Turkish (Windows Latin 5)"
        case .japaneseEUC: "Japanese (EUC)"
        case .shiftJIS: "Japanese (Shift JIS)"
        case .iso2022JP: "Japanese (ISO 2022-JP)"
        case .utf16: "Unicode (UTF-16)"
        case .utf16BigEndian: "Unicode (UTF-16BE)"
        case .utf16LittleEndian: "Unicode (UTF-16LE)"
        case .utf32: "Unicode (UTF-32)"
        case .utf32BigEndian: "Unicode (UTF-32BE)"
        case .utf32LittleEndian: "Unicode (UTF-32LE)"
        }
    }
}
