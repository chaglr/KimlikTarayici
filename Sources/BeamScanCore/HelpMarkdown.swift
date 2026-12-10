import Foundation

/// The small Markdown subset the help pages use, split into blocks the help window lays out:
/// headings (#, ##, ###), paragraphs, bullet and numbered lists (one level of nesting) and pipe tables.
/// Inline formatting (bold, code, links) stays in the text for `AttributedString(markdown:)`.
public enum HelpBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    /// `indent` 0 for a top-level item, 1 for a nested one; `marker` is "•" or the item number with a dot.
    case listItem(marker: String, indent: Int, text: String)
    /// The first row is the header; the separator row (`|---|`) is dropped.
    case table([[String]])
}

public enum HelpMarkdown {
    public static func blocks(_ markdown: String) -> [HelpBlock] {
        var blocks: [HelpBlock] = []
        var paragraph: [String] = []
        var table: [[String]] = []

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            if !table.isEmpty { blocks.append(.table(table)) }
            paragraph = []
            table = []
        }

        for rawLine in markdown.components(separatedBy: .newlines) {
            let indent = rawLine.prefix { $0 == " " }.count
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                flush()
            } else if let heading = heading(line) {
                flush()
                blocks.append(heading)
            } else if line.hasPrefix("|") {
                if !paragraph.isEmpty { flush() }
                let cells = tableCells(line)
                if !cells.allSatisfy(isSeparator) { table.append(cells) }
            } else if let item = listItem(line, indent: indent) {
                flush()
                blocks.append(item)
            } else if case .listItem(let marker, let level, let text)? = blocks.last, paragraph.isEmpty, indent > 0 {
                // A wrapped continuation line of the previous list item.
                blocks[blocks.count - 1] = .listItem(marker: marker, indent: level, text: text + " " + line)
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks
    }

    private static func heading(_ line: String) -> HelpBlock? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...maxHeadingLevel).contains(hashes), line.dropFirst(hashes).first == " " else { return nil }
        return .heading(level: hashes, text: String(line.dropFirst(hashes + 1)))
    }

    private static func listItem(_ line: String, indent: Int) -> HelpBlock? {
        let level = indent >= nestedIndent ? 1 : 0
        if line.hasPrefix("- ") || line.hasPrefix("* ") {
            return .listItem(marker: "•", indent: level, text: String(line.dropFirst(2)))
        }
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, line.dropFirst(digits.count).hasPrefix(". ") else { return nil }
        return .listItem(marker: "\(digits).", indent: level, text: String(line.dropFirst(digits.count + 2)))
    }

    private static func tableCells(_ line: String) -> [String] {
        var body = Substring(line)
        if body.hasPrefix("|") { body = body.dropFirst() }
        if body.hasSuffix("|") { body = body.dropLast() }
        return body.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func isSeparator(_ cell: String) -> Bool {
        !cell.isEmpty && cell.allSatisfy { $0 == "-" || $0 == ":" }
    }

    static let maxHeadingLevel = 3
    /// Spaces before a list marker that make it a nested item.
    static let nestedIndent = 2
}
