import Foundation

extension CSVEncoding {
    public var supportsBOM: Bool {
        switch self {
        case .utf8, .utf16, .utf16BigEndian, .utf16LittleEndian, .utf32, .utf32BigEndian, .utf32LittleEndian: true
        default: false
        }
    }
}

public enum EditorReader {
    public static func open(_ data: Data, as manual: CSVConfiguration? = nil) throws -> CSVReadResult {
        let reader = CSVReader(interpretsNumbers: false)
        let mark = CSVCodec.marks.first(where: { data.starts(with: $0.1) })?.0
        if var manual {
            // Keep the BOM's original endianness even when the user chose generic UTF-16/32.
            switch (manual.encoding, mark) {
            case (.utf16, .utf16BigEndian), (.utf16, .utf16LittleEndian), (.utf32, .utf32BigEndian), (.utf32, .utf32LittleEndian):
                if let mark { manual.encoding = mark }
            default: break
            }
            return try reader.read(data, configuration: manual)
        }
        let encodings: [CSVEncoding]
        if let mark {
            encodings = [mark]
        } else if data.prefix(65536).contains(0) {
            encodings = [.utf16LittleEndian, .utf16BigEndian, .utf32LittleEndian, .utf32BigEndian]
        } else if !data.contains(27), String(data: data, encoding: .utf8) != nil {
            // Avoid running every single-byte legacy decoder on unambiguous UTF-8.
            encodings = [.utf8]
        } else {
            encodings = CSVEncoding.allCases.filter { !$0.supportsBOM || $0 == .utf8 }
        }
        let detection = try CSVDetector(reader: reader).detect(data, encodings: encodings)
        guard let config = detection.candidates.first?.configuration else { throw CSVError.decodingFailed(encodings.first ?? .utf8) }
        let result = try detection.readResult(for: config) ?? reader.read(data, configuration: config)
        if result.table.rows.prefix(8).contains(where: { $0.contains(where: { $0.literal.utf8.contains(0) }) }) {
            throw CSVError.invalidConfiguration("The input contains binary data.")
        }
        return result
    }

    public static func matchesNumber(_ value: String, mark: CSVDecimalMark) -> Bool {
        CSVNumber.matches(value, mark: mark)
    }
}
