import XCTest
@testable import ShowreadyCore

final class PhotoDescriberTests: XCTestCase {
    private func completion(_ content: String) -> Data {
        let body: [String: Any] = ["choices": [["message": ["content": content]]]]
        return try! JSONSerialization.data(withJSONObject: body)
    }

    func testParsesTitleAndDescription() throws {
        let info = try PhotoDescriber.parse(completion(#"{"title": "Laundry Room.", "description": "Bright laundry room with white cabinets."}"#))
        XCTAssertEqual(info.title, "Laundry Room")
        XCTAssertEqual(info.description, "Bright laundry room with white cabinets.")
    }

    func testFindsJSONInsideExtraText() throws {
        let info = try PhotoDescriber.parse(completion("Here you go:\n{\"title\":\"Kitchen\",\"description\":\"Granite counters.\"}"))
        XCTAssertEqual(info.title, "Kitchen")
    }

    func testRejectsEmptyTitle() {
        XCTAssertThrowsError(try PhotoDescriber.parse(completion(#"{"title": "", "description": "x"}"#)))
    }

    func testInstructionsKeepCaptionsHonestAndFairHousingSafe() {
        let p = PhotoDescriber.instructions(kind: .interior)
        XCTAssertTrue(p.contains("Ignore furniture"))
        XCTAssertTrue(p.contains("Never mention people, families"))
    }
}
