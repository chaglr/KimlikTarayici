import Foundation
import Testing
@testable import BeamScanCore

struct HelpMarkdownTests {
    @Test func parsesTheHelpSubset() {
        let markdown = """
        # Title

        First line
        continues here.

        ## Section
        - item **bold**
        - item two
          - nested
        1. first
        2. second

        | Key | Action |
        |---|---|
        | ⌘T | Scan |
        """
        #expect(HelpMarkdown.blocks(markdown) == [
            .heading(level: 1, text: "Title"),
            .paragraph("First line continues here."),
            .heading(level: 2, text: "Section"),
            .listItem(marker: "•", indent: 0, text: "item **bold**"),
            .listItem(marker: "•", indent: 0, text: "item two"),
            .listItem(marker: "•", indent: 1, text: "nested"),
            .listItem(marker: "1.", indent: 0, text: "first"),
            .listItem(marker: "2.", indent: 0, text: "second"),
            .table([["Key", "Action"], ["⌘T", "Scan"]])
        ])
    }

    @Test func hashWithoutSpaceIsNotAHeading() {
        #expect(HelpMarkdown.blocks("#hashtag") == [.paragraph("#hashtag")])
    }
}
