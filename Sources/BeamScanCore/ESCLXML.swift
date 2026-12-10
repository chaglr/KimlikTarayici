import Foundation

/// Minimal namespace-agnostic XML tree: element names are reduced to their local part, so any prefix or
/// default namespace works. Parsing is lenient: on a syntax error whatever was read so far is kept.
struct ESCLXMLNode {
    var name: String
    var text = ""
    var children: [ESCLXMLNode] = []

    /// Trimmed character data (CDATA included).
    var value: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func parse(_ xml: String) -> ESCLXMLNode {
        let builder = Builder()
        let parser = XMLParser(data: Data(xml.utf8))
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
        return builder.finish()
    }

    func descendants(_ name: String) -> [ESCLXMLNode] {
        children.flatMap { ($0.name == name ? [$0] : []) + $0.descendants(name) }
    }

    func firstDescendant(_ name: String) -> ESCLXMLNode? {
        for child in children {
            if child.name == name { return child }
            if let found = child.firstDescendant(name) { return found }
        }
        return nil
    }

    private final class Builder: NSObject, XMLParserDelegate {
        private var stack = [ESCLXMLNode(name: "")]

        func finish() -> ESCLXMLNode {
            while stack.count > 1 { close() }
            return stack[0]
        }

        private func close() {
            let node = stack.removeLast()
            stack[stack.count - 1].children.append(node)
        }

        func parser(
            _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
            qualifiedName qName: String?, attributes attributeDict: [String: String]
        ) {
            stack.append(ESCLXMLNode(name: elementName.split(separator: ":").last.map(String.init) ?? elementName))
        }

        func parser(
            _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?
        ) {
            if stack.count > 1 { close() }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack[stack.count - 1].text += string
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            stack[stack.count - 1].text += String(bytes: CDATABlock, encoding: .utf8) ?? ""
        }
    }
}
