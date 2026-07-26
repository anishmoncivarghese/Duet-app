import Foundation

// swiftlint:disable large_tuple
// RGB is intentionally a 3-tuple; ContrastRatio is a self-contained utility.

/// WCAG 2.1 relative luminance contrast ratio.
/// Inputs are linear RGB in [0, 1].
enum ContrastRatio {
    static func between(
        _ first: (Double, Double, Double),
        _ second: (Double, Double, Double)
    ) -> Double {
        let luminanceFirst = luminance(first)
        let luminanceSecond = luminance(second)
        let lighter = max(luminanceFirst, luminanceSecond)
        let darker = min(luminanceFirst, luminanceSecond)
        return (lighter + 0.05) / (darker + 0.05)
    }

    static func meetsAA(_ ratio: Double, largeText: Bool) -> Bool {
        largeText ? ratio >= 3.0 : ratio >= 4.5
    }

    private static func luminance(_ rgb: (Double, Double, Double)) -> Double {
        let red = linearChannel(rgb.0)
        let green = linearChannel(rgb.1)
        let blue = linearChannel(rgb.2)
        return 0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    private static func linearChannel(_ value: Double) -> Double {
        value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}

// swiftlint:enable large_tuple
