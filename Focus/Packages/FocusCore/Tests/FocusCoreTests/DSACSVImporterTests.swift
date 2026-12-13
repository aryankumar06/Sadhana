import FocusCore
import Foundation
import XCTest

final class DSACSVImporterTests: XCTestCase {
    private let sheetID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    func testDeterministicUUIDv5MatchesRFC4122VectorAndIsStable() {
        // RFC 4122 Appendix B / Python uuid5 DNS vector:
        let dnsNamespace = UUID(uuidString: "6ba7b810-9dad-11d1-80b4-00c04fd430c8")!
        let generated = DeterministicUUID.v5(namespace: dnsNamespace, name: "python.org")
        XCTAssertEqual(generated.uuidString.lowercased(), "886313e1-3b8a-5372-9b90-0c9aee199e5d")

        let id1 = DeterministicUUID.v5(namespace: DeterministicUUID.dsaProblemNamespace, name: "sheet|two sum")
        let id2 = DeterministicUUID.v5(namespace: DeterministicUUID.dsaProblemNamespace, name: "sheet|two sum")
        let id3 = DeterministicUUID.v5(namespace: DeterministicUUID.dsaProblemNamespace, name: "sheet|three sum")
        XCTAssertEqual(id1, id2)
        XCTAssertNotEqual(id1, id3)
    }

    func testParsesQuotedCommasNewlinesDoubledQuotesBOMAndCRLF() throws {
        let csv = "\u{FEFF}Title,Topic,Difficulty,URL,Status,Tags,Notes,Approach,IgnoredExtra\r\n" +
            "\"Two Sum\",Arrays,Easy,https://leetcode.com/problems/two-sum/?env=study,Solved,\"array, hash\",\"Line 1\nLine 2 \"\"quoted\"\"\",Use hash map,foo\r\n" +
            "\"Valid, Parentheses\",Stacks and Queues,Easy,http://insecure.example.com/bad,In Progress,stack,Check empty stack,,bar\r\n" +
            "   ,Arrays,Medium,,,,,\r\n"

        let result = try DSACSVImporter.parse(csv, sheetID: sheetID)
        XCTAssertEqual(result.ignoredColumnCount, 1)
        XCTAssertEqual(result.rows.count, 2)
        XCTAssertEqual(result.warnings.count, 2) // insecure URL + missing title on line 5

        let first = result.rows[0]
        XCTAssertEqual(first.title, "Two Sum")
        XCTAssertEqual(first.topicName, "Arrays")
        XCTAssertEqual(first.difficulty, .easy)
        XCTAssertEqual(first.platform, .leetcode)
        XCTAssertEqual(first.status, .solved)
        XCTAssertEqual(first.tags, ["array", "hash"])
        XCTAssertEqual(first.notesText, "Line 1\nLine 2 \"quoted\"")
        XCTAssertEqual(first.solutionApproach, "Use hash map")
        XCTAssertEqual(first.importKey, "https://leetcode.com/problems/two-sum")

        let second = result.rows[1]
        XCTAssertEqual(second.title, "Valid, Parentheses")
        XCTAssertEqual(second.urlString, "")
        XCTAssertEqual(second.status, .inProgress)
        XCTAssertEqual(second.importKey, "valid, parentheses|stacks and queues")
    }

    func testRejectsEmptyInputMissingTitleColumnAndOversizedInput() {
        XCTAssertThrowsError(try DSACSVImporter.parse("   \n ", sheetID: sheetID)) { error in
            XCTAssertEqual(error as? DSACSVImportError, .emptyInput)
        }
        XCTAssertThrowsError(try DSACSVImporter.parse("Topic,Difficulty\nArrays,Easy\n", sheetID: sheetID)) { error in
            XCTAssertEqual(error as? DSACSVImportError, .missingTitleColumn)
        }
        let oversized = String(repeating: "a", count: DSACSVImporter.maxBytes + 1)
        XCTAssertThrowsError(try DSACSVImporter.parse(oversized, sheetID: sheetID)) { error in
            XCTAssertEqual(error as? DSACSVImportError, .fileTooLarge(maxBytes: DSACSVImporter.maxBytes))
        }
    }

    func testRejectsMoreThanMaxRowsWithoutPartialReturn() {
        var lines = ["title"]
        lines.reserveCapacity(DSACSVImporter.maxRows + 2)
        for i in 1...(DSACSVImporter.maxRows + 1) {
            lines.append("P\(i)")
        }
        let csv = lines.joined(separator: "\n")
        XCTAssertThrowsError(try DSACSVImporter.parse(csv, sheetID: sheetID)) { error in
            XCTAssertEqual(error as? DSACSVImportError, .tooManyRows(maxRows: DSACSVImporter.maxRows))
        }
    }

    func testCuratedPresetSheetsParseCleanlyWithValidProblemsAndLinks() throws {
        for preset in DSASheetDTO.presetTemplates {
            let csv = try XCTUnwrap(DSACuratedSheetsCatalog.csv(forTemplateNamed: preset.name))
            let result = try DSACSVImporter.parse(csv, sheetID: sheetID)
            XCTAssertGreaterThan(result.rows.count, 50, "Expected rich problem set for \(preset.name)")
            XCTAssertTrue(result.warnings.isEmpty, "Unexpected CSV warnings for \(preset.name): \(result.warnings)")
            XCTAssertTrue(result.rows.allSatisfy { !$0.topicName.isEmpty && !$0.urlString.isEmpty })
            XCTAssertEqual(
                Set(result.rows.map(\.deterministicID)).count,
                result.rows.count,
                "Expected unique deterministic IDs for \(preset.name)"
            )
            if preset.name == "Striver A2Z" {
                XCTAssertEqual(result.rows.count, 455)
                XCTAssertEqual(Set(result.rows.map(\.topicName)).count, 18)
            }
        }
    }
}
