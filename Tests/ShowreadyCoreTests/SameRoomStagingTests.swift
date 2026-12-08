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

final class RevisionPromptTests: XCTestCase {
    func testRevisionKeepsEverythingButTheRequest() {
        let p = PromptBuilder.revisionPrompt(" add a sofa facing the TV ", kind: .interior)
        XCTAssertTrue(p.contains("CHANGE TO MAKE:\nadd a sofa facing the TV"))
        XCTAssertTrue(p.contains("Make ONLY the change requested"))
        XCTAssertTrue(p.contains("one exception to the rules about adding objects"))
    }
}
