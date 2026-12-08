import XCTest
@testable import ShowreadyCore

final class StructureLockTests: XCTestCase {
    func testStructureLockLeadsEveryPrompt() {
        for kind in PhotoKind.allCases {
            var o = EditOptions.defaults(for: kind)
            o.customInstructions = "make it nicer"
            let p = PromptBuilder.prompt(for: o)
            let lock = p.range(of: "STRUCTURE LOCK")!
            XCTAssertLessThan(lock.lowerBound, p.range(of: "EDITS TO MAKE")!.lowerBound)
            XCTAssertTrue(p.contains("under no circumstances change the structure"))
            XCTAssertTrue(p.contains("Skip any part that would add, remove, move or reshape part of the building"))
        }
        XCTAssertTrue(PromptBuilder.structureLock(.interior).contains("every wall and where it stands"))
        XCTAssertTrue(PromptBuilder.structureLock(.exterior).contains("utility lines"))
    }

    func testStrayObjectRemovalIsOptIn() {
        var o = EditOptions.defaults(for: .interior)
        XCTAssertFalse(o.removeStrayObjects)
        XCTAssertFalse(PromptBuilder.prompt(for: o).contains("stray small objects"))
        o.removeStrayObjects = true
        let p = PromptBuilder.prompt(for: o)
        XCTAssertTrue(p.contains("stray small objects"))
        XCTAssertTrue(p.contains("Never remove anything attached to or built into the building"))
        XCTAssertTrue(o.summary.contains("stray small objects removed"))
    }

    func testOptionsWithoutStrayKeyStillDecode() throws {
        var dict = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(EditOptions.defaults(for: .interior))) as! [String: Any]
        dict.removeValue(forKey: "removeStrays")
        let o = try JSONDecoder().decode(EditOptions.self, from: JSONSerialization.data(withJSONObject: dict))
        XCTAssertFalse(o.removeStrayObjects)
    }

    /// A kitchen with "fire in fireplace" on got flames in the oven.
    func testFireIsLimitedToARealFireplace() {
        var o = EditOptions.defaults(for: .interior)
        o.fireInFireplace = true
        let p = PromptBuilder.prompt(for: o)
        XCTAssertTrue(p.contains("ONLY if this photo shows a real fireplace"))
        XCTAssertTrue(p.contains("An oven, range, stove"))
        XCTAssertTrue(p.contains("skip this edit entirely"))
        XCTAssertTrue(p.contains("never apply the edit to a different object"))
    }
}
