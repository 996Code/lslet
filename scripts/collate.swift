// Helper for scripts/localize_zh_hans.py
// Sorts string-catalog keys using ICU collation, the same order Xcode uses when
// it rewrites Localizable.xcstrings.
//
// Usage: swift scripts/collate.swift < keys.json > sorted.json
//   input  : JSON array of strings
//   output : JSON array of the same strings, sorted
import Foundation

let input = String(data: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? "[]"

guard let data = input.data(using: .utf8),
      let keys = try? JSONSerialization.jsonObject(with: data) as? [String]
else {
    FileHandle.standardError.write(Data("invalid JSON input\n".utf8))
    exit(1)
}

let sorted = keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }

let output = try! JSONSerialization.data(withJSONObject: sorted, options: [.withoutEscapingSlashes])
FileHandle.standardOutput.write(output)
