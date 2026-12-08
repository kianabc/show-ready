import XCTest
@testable import ShowreadyCore

final class AgentInstructionsTests: XCTestCase {
    func testToneRequestsAllowedOnlyWithInstructions() {
        var o = EditOptions()
        o.kind = .interior
        XCTAssertFalse(PromptBuilder.prompt(for: o, hasMask: false).contains("Only that named surface"))
        o.customInstructions = "make the carpet look lighter"
        let p = PromptBuilder.prompt(for: o, hasMask: false)
        XCTAssertTrue(p.contains("THE AGENT'S OWN REQUESTS"))
        XCTAssertTrue(p.contains("make the carpet look lighter"))
        XCTAssertTrue(p.contains("Only that named surface"))
        XCTAssertTrue(p.contains("Change only the things these requests name"))
        // No example that invites recoloring other floors.
        XCTAssertFalse(p.contains("warmer wood floors"))
        XCTAssertTrue(p.contains("STRUCTURE LOCK"))
    }

    func testInstructionsFlagAndLogOnOneLine() {
        var o = EditOptions()
        o.colorAndExposure = false
        o.customInstructions = "lighter carpet\nwarmer floors"
        XCTAssertTrue(o.isMaterialAlteration)
        XCTAssertTrue(o.summary.contains("agent instructions: lighter carpet / warmer floors"))
    }
}

final class ColorFidelityTests: XCTestCase {
    func testEveryPromptKeepsSurfaceColorsAndLightsDontTint() {
        var o = EditOptions.defaults(for: .interior)
        o.lightsOn = true
        let p = PromptBuilder.prompt(for: o)
        XCTAssertTrue(p.contains("COLOR FIDELITY"))
        XCTAssertTrue(p.contains("must not tint the room"))
        XCTAssertFalse(p.contains("warm, realistic glow"))
    }
}
