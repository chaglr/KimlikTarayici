// Checks the app's String Catalogs. Run from the package root:  swift Tools/check-strings.swift
//
// 1. Sources/KimlikTarayici/Resources/Localizable.xcstrings and InfoPlist.xcstrings are valid JSON catalogs
//    with source language en (the keys are the English texts).
// 2. Every key is translated (state "translated") into tr, de, fr, es, it, nl and pl. English plural
//    variations, if any, are checked like the other languages.
// 3. Every translation, including each plural variation, uses the key's format specifiers (%@, %lld…;
//    positional %1$@ allowed; a plural form may leave out the count, as in "The first card").
// 4. Every UI string in Sources (loc("…") and SwiftUI literals such as Text("…"), Button("…"), Label("…"),
//    .help("…")) has a key in Localizable.xcstrings, so new strings are caught automatically.
// 5. No Turkish-specific letters appear in code, scripts or docs (.swift, .sh, .command, .yml, .md, .plist);
//    localized resources in *.lproj folders (the help pages) are exempt
//    outside the String Catalogs. Turkish exists only as a translation. German test fixtures are allow-listed:
//    there only the letters that German does not use are rejected.
// Exits with status 1 on any problem.

import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let catalogs = root.appending(path: "Sources/KimlikTarayici/Resources")
let sourceLanguage = "en"
let languages = ["tr", "de", "fr", "es", "it", "nl", "pl"]
let infoPlistKeys: Set = ["CFBundleDisplayName", "CFBundleName", "NSLocalNetworkUsageDescription"]
/// SwiftUI literals that are not text to translate (example input, placeholders).
let verbatimLiterals: Set = ["192.168.1.20", "–"]

var problems: [String] = []
func fail(_ message: String) { problems.append(message) }

// MARK: - Format specifiers

/// Specifier kinds by argument position: "@" for objects, "int" for %d/%ld/%lld…, "float" for %f/%lf…
func specifiers(in text: String) -> [Int: String] {
    let pattern = #/%(?:(\d+)\$)?[-+ #0]*\d*(?:\.\d+)?(hh|h|ll|l|q|z|t|j|L)?([@dDiuUxXoOfFeEgGcCsSp%])/#
    var result: [Int: String] = [:]
    var next = 1
    for match in text.matches(of: pattern) {
        let conversion = String(match.output.3)
        if conversion == "%" { continue }
        let kind = switch conversion {
        case "@": "@"
        case "f", "F", "e", "E", "g", "G": "float"
        case "s", "S", "c", "C", "p": conversion
        default: "int"
        }
        let position = match.output.1.flatMap { Int($0) } ?? next
        next = position + 1
        result[position] = kind
    }
    return result
}

func describe(_ specs: [Int: String]) -> String {
    specs.keys.sorted().map { "\($0):\(specs[$0] ?? "")" }.joined(separator: " ")
}

// MARK: - Catalogs

/// Every translated value of one localization: a plain string unit, or the forms of a plural variation.
func values(of localization: [String: Any], key: String, where place: String) -> [(label: String, text: String, isPluralForm: Bool)] {
    func unit(_ object: Any?, _ label: String) -> (String, String)? {
        guard let unit = (object as? [String: Any])?["stringUnit"] as? [String: Any], let text = unit["value"] as? String else {
            fail("\(place): \"\(key)\" \(label) has no stringUnit value")
            return nil
        }
        if unit["state"] as? String != "translated" { fail("\(place): \"\(key)\" \(label) is not marked translated") }
        if text.trimmingCharacters(in: .whitespaces).isEmpty { fail("\(place): \"\(key)\" \(label) is empty") }
        if key.contains("Apple Intelligence"), !text.contains("Apple Intelligence") {
            fail("\(place): \"\(key)\" \(label) must preserve the Apple Intelligence brand name")
        }
        return (label, text)
    }
    if let variations = localization["variations"] as? [String: Any] {
        guard let plural = variations["plural"] as? [String: Any], plural["other"] != nil else {
            fail("\(place): \"\(key)\" variations need a plural with an \"other\" form")
            return []
        }
        return plural.keys.sorted().compactMap { category in
            unit(plural[category], "plural.\(category)").map { ($0.0, $0.1, true) }
        }
    }
    return unit(localization, "value").map { [($0.0, $0.1, false)] } ?? []
}

func loadCatalog(_ name: String) -> [String: [String: Any]] {
    let url = catalogs.appending(path: name)
    guard let data = try? Data(contentsOf: url) else {
        fail("\(name) is missing")
        return [:]
    }
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        fail("\(name) is not valid JSON")
        return [:]
    }
    if json["sourceLanguage"] as? String != sourceLanguage { fail("\(name): sourceLanguage must be \(sourceLanguage)") }
    if json["version"] == nil { fail("\(name): version is missing") }
    guard let strings = json["strings"] as? [String: [String: Any]] else {
        fail("\(name): no strings")
        return [:]
    }
    for (key, entry) in strings {
        let localizations = entry["localizations"] as? [String: Any] ?? [:]
        let expected = specifiers(in: key)
        if let english = localizations["en"] as? [String: Any] {
            for (label, text, isPluralForm) in values(of: english, key: key, where: "\(name) [en]") {
                let found = specifiers(in: text)
                let matches = isPluralForm
                    ? found.allSatisfy { expected[$0.key] == $0.value } && Set(expected.keys).subtracting(found.keys).count <= 1
                    : found == expected
                if !matches { fail("\(name) [en]: \"\(key)\" [\(describe(expected))] but \(label) \"\(text)\" [\(describe(found))]") }
            }
        }
        for language in languages {
            let place = "\(name) [\(language)]"
            guard let localization = localizations[language] as? [String: Any] else {
                fail("\(place): \"\(key)\" is not translated")
                continue
            }
            for (label, text, isPluralForm) in values(of: localization, key: key, where: place) {
                let found = specifiers(in: text)
                // A plural form may drop the count ("The first card"), but nothing else may differ.
                let matches = isPluralForm
                    ? found.allSatisfy { expected[$0.key] == $0.value } && Set(expected.keys).subtracting(found.keys).count <= 1
                    : found == expected
                if !matches {
                    fail("\(place): \"\(key)\" [\(describe(expected))] but \(label) \"\(text)\" [\(describe(found))]")
                }
            }
        }
    }
    return strings
}

let localizable = loadCatalog("Localizable.xcstrings")
let infoPlist = loadCatalog("InfoPlist.xcstrings")
if Set(infoPlist.keys) != infoPlistKeys {
    fail("InfoPlist.xcstrings keys \(infoPlist.keys.sorted()), expected \(infoPlistKeys.sorted())")
}

// MARK: - Sources

/// A string literal from the sources with each `\(…)` interpolation replaced by a wildcard.
struct SourceString {
    var parts: [String]  // literal text around the interpolations
    var location: String

    var isPlain: Bool { parts.count == 1 }
    var text: String { parts.joined(separator: "…") }

    func matches(_ key: String) -> Bool {
        let escaped = parts.map { NSRegularExpression.escapedPattern(for: $0.replacingOccurrences(of: "%", with: "%%")) }
        let pattern = "^" + escaped.joined(separator: "%(?:@|lld)") + "$"
        return key.range(of: pattern, options: .regularExpression) != nil
    }
}

/// Reads a Swift string literal starting at `index` (just after the opening quote(s)).
func readLiteral(_ chars: [Character], from start: Int, multiline: Bool) -> (parts: [String], end: Int)? {
    var parts = [""]
    var index = start
    while index < chars.count {
        let char = chars[index]
        if multiline, char == "\"", index + 2 < chars.count, chars[index + 1] == "\"", chars[index + 2] == "\"" {
            return (parts, index + 3)
        }
        if !multiline, char == "\"" { return (parts, index + 1) }
        if !multiline, char == "\n" { return nil }
        if char == "\\", index + 1 < chars.count {
            let next = chars[index + 1]
            switch next {
            case "(":
                // Skip the interpolated expression, including nested parentheses and string literals.
                var depth = 1, cursor = index + 2
                while cursor < chars.count, depth > 0 {
                    if chars[cursor] == "\"" {
                        cursor += 1
                        while cursor < chars.count, chars[cursor] != "\"" { cursor += chars[cursor] == "\\" ? 2 : 1 }
                    } else if chars[cursor] == "(" {
                        depth += 1
                    } else if chars[cursor] == ")" {
                        depth -= 1
                    }
                    cursor += 1
                }
                parts.append("")
                index = cursor
                continue
            case "n": parts[parts.count - 1].append("\n")
            case "t": parts[parts.count - 1].append("\t")
            case "\n":
                // Line continuation in a multi-line literal: skip the newline and the next line's indentation.
                index += 2
                while index < chars.count, chars[index] == " " { index += 1 }
                continue
            default: parts[parts.count - 1].append(next)
            }
            index += 2
            continue
        }
        parts[parts.count - 1].append(char)
        index += 1
    }
    return nil
}

/// Strips the indentation of a multi-line literal (that of its closing delimiter) and the surrounding newlines.
func dedent(_ parts: [String]) -> [String] {
    let joined = parts.joined(separator: "\u{1}")
    var lines = joined.components(separatedBy: "\n")
    let closing = lines.last ?? ""
    let indent = closing.prefix { $0 == " " }.count
    lines.removeLast()
    if lines.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeFirst() }
    let text = lines.map { String($0.dropFirst(min(indent, $0.prefix { $0 == " " }.count))) }.joined(separator: "\n")
    return text.components(separatedBy: "\u{1}")
}

let callPattern = #/(?:String\(localized: |\bloc|\bText|\bButton|\bLabel|\bToggle|\bPicker|\bMenu|\bTextField|\bWindow|\.help|\.navigationTitle|\.accessibilityLabel|prompt: Text)\(?("""|")/#
var sourceStrings: [SourceString] = []
let sourceRoot = root.appending(path: "Sources")
let enumerator = FileManager.default.enumerator(at: sourceRoot, includingPropertiesForKeys: nil)
while let url = enumerator?.nextObject() as? URL {
    guard url.pathExtension == "swift", let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
    let chars = Array(source)
    let lines = source.components(separatedBy: "\n")
    for (number, line) in lines.enumerated() where !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") {
        for match in line.matches(of: callPattern) {
            let offset = lines[..<number].reduce(0) { $0 + $1.count + 1 } + line.distance(from: line.startIndex, to: match.range.upperBound)
            let multiline = match.output.1 == "\"\"\""
            guard var literal = readLiteral(chars, from: offset, multiline: multiline) else { continue }
            if multiline { literal.parts = dedent(literal.parts) }
            let location = "\(url.path.replacingOccurrences(of: root.path + "/", with: "")):\(number + 1)"
            sourceStrings.append(SourceString(parts: literal.parts, location: location))
        }
    }
}

var used: Set<String> = []
for string in sourceStrings {
    if string.isPlain, verbatimLiterals.contains(string.parts[0]) { continue }
    if string.isPlain, let key = string.parts.first, localizable[key] != nil {
        used.insert(key)
        continue
    }
    let hits = localizable.keys.filter { string.matches($0) }
    if hits.isEmpty { fail("\(string.location): no \(sourceLanguage) key for \"\(string.text)\"") }
    used.formUnion(hits)
}
let unused = Set(localizable.keys).subtracting(used).sorted()

// MARK: - Turkish outside the catalogs

/// Turkish-specific letters, as scalars so that this script itself stays free of them:
/// c-cedilla, g-breve, dotless i, dotted I, o-umlaut, s-cedilla, u-umlaut and their capitals.
let turkishScalars: [UInt32] = [0xE7, 0x11F, 0x131, 0x130, 0xF6, 0x15F, 0xFC, 0xC7, 0x11E, 0xD6, 0x15E, 0xDC]
/// The letters of those that German also uses (o-umlaut, u-umlaut and capitals).
let germanScalars: Set<UInt32> = [0xF6, 0xFC, 0xD6, 0xDC]
/// Files with German test data (template names, ASCII folding): only the non-German Turkish letters count there.
let germanFixtureFiles: Set = ["Sources/KimlikCore/DocumentTemplate.swift", "Tests/KimlikCoreTests/DocumentTests.swift"]
let checkedExtensions: Set = ["swift", "sh", "command", "yml", "yaml", "md", "plist"]
let skippedDirectories: Set = [".build", ".git", ".swiftpm", ".design-shots"]

let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey])
var checkedFiles = 0
while let url = walker?.nextObject() as? URL {
    // Localized resources (help pages in xx.lproj) are translations by design.
    if skippedDirectories.contains(url.lastPathComponent) || url.pathExtension == "app" || url.pathExtension == "lproj" {
        walker?.skipDescendants()
        continue
    }
    guard checkedExtensions.contains(url.pathExtension), let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
    checkedFiles += 1
    let relative = url.path.replacingOccurrences(of: root.path + "/", with: "")
    let forbidden = germanFixtureFiles.contains(relative) ? Set(turkishScalars).subtracting(germanScalars) : Set(turkishScalars)
    for (number, line) in text.components(separatedBy: "\n").enumerated() where line.unicodeScalars.contains(where: { forbidden.contains($0.value) }) {
        fail("\(relative):\(number + 1): Turkish text outside the String Catalogs")
    }
}

// MARK: - Report

print("Languages: \(sourceLanguage) (source), \(languages.joined(separator: ", "))")
let pluralCount = localizable.values.filter { entry in
    (entry["localizations"] as? [String: Any])?.values.contains { ($0 as? [String: Any])?["variations"] != nil } == true
}.count
print("Localizable keys: \(localizable.count) (plural: \(pluralCount)), InfoPlist keys: \(infoPlist.count)")
print("UI strings found in Sources: \(sourceStrings.count); files checked for Turkish letters: \(checkedFiles)")
if !unused.isEmpty {
    print("Note: keys not found in Sources (built elsewhere or obsolete):")
    for key in unused { print("  \"\(key)\"") }
}
if problems.isEmpty {
    print("OK: catalogs are valid, complete and consistent with Sources.")
} else {
    print("\(problems.count) problem(s):")
    for problem in problems { print("  - \(problem)") }
    exit(1)
}
