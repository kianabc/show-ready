import XCTest
@testable import ShowreadyCore

final class SameRoomStagingTests: XCTestCase {
    func testPlanReplacesOrdinaryStagingAndIsQuoted() {
        var o = EditOptions.defaults(for: .interior)
        o.staging = .modern
        let plan = "Gray linen sofa against the wall with two windows."
        let prompt = PromptBuilder.prompt(for: o, stagingPlan: plan)
        XCTAssertTrue(prompt.contains(plan))
        XCTAssertTrue(prompt.contains("SAME ROOM"))
        XCTAssertTrue(prompt.contains("must not appear"))
        XCTAssertFalse(prompt.contains("appropriate to the room's function"))
    }

    func testNoPlanKeepsOrdinaryStaging() {
        var o = EditOptions.defaults(for: .interior)
        o.staging = .modern
        let prompt = PromptBuilder.prompt(for: o, stagingPlan: "  ")
        XCTAssertFalse(prompt.contains("SAME ROOM"))
    }

    func testParsePlan() throws {
        XCTAssertEqual(try PhotoDescriber.parsePlan(text: "Here: {\"plan\": \" Bed against the closet wall. \"}"),
                       "Bed against the closet wall.")
        XCTAssertThrowsError(try PhotoDescriber.parsePlan(text: "{\"plan\": \"\"}"))
    }

    func testPlanInstructionsAvoidLeftRight() {
        XCTAssertTrue(PhotoDescriber.stagingPlanInstructions.contains("Never say left or right"))
    }
}
