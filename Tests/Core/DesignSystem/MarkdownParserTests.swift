import Foundation
import Testing
@testable import ProjectManager

struct MarkdownParserTests {
    @Test func headingLevels() {
        let blocks = MarkdownParser.blocks(from: "# One\n\n## Two\n\n### Three")
        let levels = blocks.compactMap { block -> Int? in
            if case .heading(let level, _) = block { level } else { nil }
        }
        #expect(levels == [1, 2, 3])
    }

    @Test func bulletItemsKeepDepth() {
        let blocks = MarkdownParser.blocks(from: "- A\n  - B\n- C")
        let items = blocks.compactMap { block -> (String, Int)? in
            if case .listItem(let marker, let depth, _) = block {
                (marker, depth)
            } else { nil }
        }
        #expect(items.map(\.0) == ["•", "•", "•"])
        #expect(items.map(\.1) == [1, 2, 1])
    }

    @Test func orderedMarkers() {
        let blocks = MarkdownParser.blocks(from: "1. A\n2. B")
        let markers = blocks.compactMap { block -> String? in
            if case .listItem(let marker, _, _) = block { marker } else { nil }
        }
        #expect(markers == ["1.", "2."])
    }

    @Test func codeBlockIsVerbatim() {
        let blocks = MarkdownParser.blocks(from: "```\nlet a = 2 * 3\n```")
        #expect(blocks == [.code("let a = 2 * 3")])
    }

    @Test func inlineBoldIsKept() {
        let blocks = MarkdownParser.blocks(from: "Some **bold** text")
        guard case .paragraph(let text) = blocks.first else {
            Testing.Issue.record("Expected a paragraph")
            return
        }
        #expect(text.runs.contains {
            $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true
        })
    }

    @Test func agentMarkerIsRemoved() {
        let marker = AgentMarker(role: .code, runID: UUID())
        let blocks = MarkdownParser.blocks(from: marker.stamp("Hi"))
        #expect(blocks.count == 1)
        guard case .paragraph(let text) = blocks.first else {
            Testing.Issue.record("Expected a paragraph")
            return
        }
        #expect(String(text.characters).hasSuffix("Hi"))
        #expect(!String(text.characters).contains("pm:agent"))
    }

    @Test func plainTextIsOneParagraph() {
        let blocks = MarkdownParser.blocks(from: "Just text")
        #expect(blocks == [.paragraph(AttributedString("Just text"))])
    }

    @Test func emptyInputGivesNoBlocks() {
        #expect(MarkdownParser.blocks(from: "").isEmpty)
        #expect(MarkdownParser.blocks(from: " \n\t ").isEmpty)
    }

    @Test func tableRowBecomesParagraphWithBars() {
        let blocks = MarkdownParser.blocks(
            from: "| A | B |\n|---|---|\n| 1 | 2 |"
        )
        let texts = blocks.compactMap { block -> String? in
            if case .paragraph(let text) = block {
                String(text.characters)
            } else { nil }
        }
        #expect(!texts.isEmpty)
        #expect(texts.allSatisfy { $0.contains("|") })
    }
}
