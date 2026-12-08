import Foundation

/// Image models tend to warm up a whole interior when they redraw it: gray
/// vinyl plank turns honey brown and gray walls go cream, whatever the prompt
/// says. This measures the cast on near-gray surfaces in the original and in
/// the AI result, and gives the per-channel gains that take back a cast the
/// AI added. A result that is *more* neutral than the original (what color
/// correction is for) is left alone.
public enum ColorGuard {
    public struct Balance: Equatable, Sendable {
        /// Mean red / green and blue / green over near-gray pixels.
        public var red: Double
        public var blue: Double
    }

    public struct Gains: Equatable, Sendable {
        public var red: Double
        public var blue: Double
        public static let none = Gains(red: 1, blue: 1)
        public var isNoOp: Bool { abs(red - 1) < 0.005 && abs(blue - 1) < 0.005 }
    }

    /// Gray-ish pixels only: walls, ceilings, gray floors, trim. Saturated
    /// things (wood cabinets, plants, sky) say nothing about a color cast.
    public static func balance(rgba: [UInt8]) -> Balance? {
        var sr = 0.0, sg = 0.0, sb = 0.0, n = 0
        var i = 0
        while i + 3 < rgba.count {
            let r = Double(rgba[i]) / 255, g = Double(rgba[i + 1]) / 255, b = Double(rgba[i + 2]) / 255
            i += 4
            let mx = max(r, g, b), mn = min(r, g, b)
            let lum = (r + g + b) / 3
            guard lum > 0.12, lum < 0.94, mx - mn < 0.14 * mx + 0.02 else { continue }
            sr += r; sg += g; sb += b; n += 1
        }
        guard n >= 50, sg > 0 else { return nil }
        return Balance(red: sr / sg, blue: sb / sg)
    }

    /// For each channel, keep whichever of the original or the result is
    /// closer to neutral, and return the gains that move the result there.
    public static func gains(original o: Balance, edited e: Balance) -> Gains {
        func target(_ orig: Double, _ edit: Double) -> Double {
            abs(orig - 1) < abs(edit - 1) ? orig : edit
        }
        func clamp(_ g: Double) -> Double { min(max(g, 0.85), 1.15) }
        return Gains(red: clamp(target(o.red, e.red) / e.red),
                     blue: clamp(target(o.blue, e.blue) / e.blue))
    }

    /// Edits whose whole point is warmer or different light.
    public static func applies(to o: EditOptions) -> Bool {
        if o.kind == .exterior && (o.sky != .keep || o.twilight) { return false }
        let words = o.customInstructions.lowercased()
        if ["warm", "cool", "color temperature", "golden", "sunset"].contains(where: words.contains) { return false }
        return true
    }
}
