import XCTest
@testable import ShowreadyCore

final class ColorGuardTests: XCTestCase {
    private func gray(_ r: UInt8, _ g: UInt8, _ b: UInt8, count: Int = 400) -> [UInt8] {
        Array((0..<count).flatMap { _ in [r, g, b, 255] })
    }

    func testTakesBackAWarmCastTheAIAdded() {
        let o = ColorGuard.balance(rgba: gray(150, 150, 150))!
        let e = ColorGuard.balance(rgba: gray(160, 150, 140))!
        let g = ColorGuard.gains(original: o, edited: e)
        XCTAssertLessThan(g.red, 1)
        XCTAssertGreaterThan(g.blue, 1)
        XCTAssertEqual(160 * g.red, 150, accuracy: 1)
    }

    func testKeepsColorCorrectionThatMadeItMoreNeutral() {
        let o = ColorGuard.balance(rgba: gray(160, 150, 140))!   // yellow original
        let e = ColorGuard.balance(rgba: gray(150, 150, 150))!   // AI neutralised it
        XCTAssertTrue(ColorGuard.gains(original: o, edited: e).isNoOp)
    }

    func testSkipsEditsMeantToChangeTheLight() {
        var o = EditOptions.defaults(for: .exterior)
        o.twilight = true
        XCTAssertFalse(ColorGuard.applies(to: o))
        XCTAssertTrue(ColorGuard.applies(to: EditOptions.defaults(for: .interior)))
    }
}

final class ModelFallbackTests: XCTestCase {
    func testFallbackStartsWithCurrentAndCoversTheRest() {
        let order = ModelCatalog.fallbackOrder(startingAt: "gpt-image-2")
        XCTAssertEqual(order.first, "gpt-image-2")
        XCTAssertEqual(Set(order), Set(ModelCatalog.defaults.map(\.id)))
        XCTAssertEqual(order.count, ModelCatalog.defaults.count)
    }

    func testRetiredModelErrorTriggersFallback() {
        XCTAssertTrue(OpenAIError.http(status: 400, message: "The model 'gpt-image-2' does not exist.").isModelGone)
        XCTAssertFalse(OpenAIError.http(status: 400, message: "Invalid size").isModelGone)
        XCTAssertFalse(OpenAIError.http(status: 403, message: "organization must be verified").isModelGone)
    }
}
