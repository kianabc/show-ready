import XCTest
@testable import ShowreadyCore

final class StagingRealismTests: XCTestCase {
    func testInteriorAndExteriorStagingAskForRealism() {
        for kind in PhotoKind.allCases {
            var o = EditOptions.defaults(for: kind)
            o.staging = .modern
            let text = PromptBuilder.stagingInstructions(o)
            XCTAssertTrue(text.contains("not a render"), "\(kind)")
            XCTAssertTrue(text.contains("no signs, word art"), "\(kind)")
        }
    }
}
