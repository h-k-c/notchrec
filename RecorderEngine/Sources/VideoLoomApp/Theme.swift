import SwiftUI

/// Shared visual tokens for the floating pill. The pill is a light, frosted glass
/// capsule (Control-Center style) with dark "ink" glyphs and per-category accent
/// colours.
enum Theme {
    // Palette — deepened/saturated so coloured glyphs stay rich and legible on the
    // fully-transparent glass (was a paler iOS-system set).
    // Stitch token: primary=#0058BC, error=#BA1A1A
    static let blue     = Color(red: 0.000, green: 0.345, blue: 0.737) // #0058BC (primary)
    static let blueLt   = Color(red: 0.231, green: 0.510, blue: 0.965) // #3B82F6 (record btn gradient top)
    static let red      = Color(red: 0.729, green: 0.102, blue: 0.102) // #BA1A1A (error)
    static let orange   = Color(red: 0.918, green: 0.529, blue: 0.000) // #EA8700
    static let green    = Color(red: 0.122, green: 0.639, blue: 0.271) // #1FA345
    static let purple   = Color(red: 0.576, green: 0.200, blue: 0.831) // #9333D4
    static let cyan     = Color(red: 0.039, green: 0.569, blue: 0.671) // #0A91AB

    /// Subtle hover fill — dark wash on the light glass.
    static let hover    = Color.black.opacity(0.06)

    // Ink — glyph/text colours on the light (Control-Center) glass. Deepened so
    // glyphs read strongly on the now fully-transparent glass.
    /// Primary glyph (active hover / key text).
    static let ink      = Color.black.opacity(0.92)
    /// Dimmed glyph (inactive controls).
    static let inkDim   = Color.black.opacity(0.62)
    /// Hairline separators on light glass.
    static let divider  = Color.black.opacity(0.16)

    // Category accents reused by the Settings window.
    static let screen = blue
    static let video  = blueLt
    static let audio  = green

    // Two animation curves for the whole pill, so every motion feels like the
    // same hand instead of a dozen mismatched timings:
    /// Structural motion — face switches, collapse/expand, the window resize.
    /// One spring everywhere keeps these reading as a single, unified morph.
    static let morph = Animation.spring(response: 0.40, dampingFraction: 0.9)
    /// Tactile taps — button presses and the icon "pop". A little bouncier.
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.62)
}
