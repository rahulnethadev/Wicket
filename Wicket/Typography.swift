import CoreText
import SwiftUI

/// One type scale for the whole panel.
/// DM Mono is used only for section headings; SF Pro carries everything else.
enum Typo {
    /// Registers the bundled DM Mono files. Call once at launch.
    static func registerFonts() {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    // MARK: DM Mono — headings only

    /// Section headings: "BATTING", "BANGLADESH TOUR OF SOUTH AFRICA, 2026".
    /// Use uppercased with `labelTracking`.
    static let label = Font.custom("DMMono-Medium", size: 10.5)
    static let labelTracking: CGFloat = 0.6

    // MARK: SF Pro — everything else

    /// Tabs.
    static let heading = Font.system(size: 12, weight: .medium)
    /// Team short names in the score card ("AKL").
    static let team = Font.system(size: 13, weight: .semibold)
    /// Small details: "55 ov", "7th Match · Plunket Shield", "Updated 2:12 AM".
    static let meta = Font.system(size: 11)
    static let metaStrong = Font.system(size: 11, weight: .semibold)

    // MARK: System — content

    static let title = Font.system(size: 14, weight: .semibold)
    static let body = Font.system(size: 13)
    static let bodyStrong = Font.system(size: 13, weight: .semibold)
    static let detail = Font.system(size: 12)
    static let status = Font.system(size: 12.5, weight: .semibold)
    static let score = Font.system(size: 26, weight: .bold, design: .rounded).monospacedDigit()
    static let figure = Font.system(size: 15, weight: .bold).monospacedDigit()
}

/// Spacing scale (4-pt steps) so gaps line up everywhere.
enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
}
