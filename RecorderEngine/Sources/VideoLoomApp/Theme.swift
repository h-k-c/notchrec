import SwiftUI

/// Shared visual tokens for the floating pill. The pill is a light, frosted glass
/// capsule (Control-Center style) with dark "ink" glyphs and per-category accent
/// colours.
enum Theme {
    // Palette — matches the widget's CSS custom properties.
    static let blue     = Color(red: 0.231, green: 0.510, blue: 0.965) // #3B82F6
    static let blueLt   = Color(red: 0.376, green: 0.647, blue: 0.980) // #60A5FA
    static let red      = Color(red: 1.000, green: 0.231, blue: 0.188) // #FF3B30
    static let orange   = Color(red: 1.000, green: 0.624, blue: 0.039) // #FF9F0A
    static let green    = Color(red: 0.204, green: 0.816, blue: 0.345) // #34D058
    static let purple   = Color(red: 0.686, green: 0.322, blue: 0.871) // #AF52DE
    static let cyan     = Color(red: 0.188, green: 0.690, blue: 0.780) // #30B0C7

    /// Pale blue wash behind an active source icon (`--blue-pale`).
    static let bluePale = Color(red: 0.376, green: 0.647, blue: 0.980).opacity(0.18)
    /// Subtle hover fill (`--hover`) — dark wash now that the pill is light glass.
    static let hover    = Color.black.opacity(0.06)

    // Ink — glyph/text colours on the light (Control-Center) glass.
    /// Primary glyph (active hover / key text).
    static let ink      = Color.black.opacity(0.82)
    /// Dimmed glyph (inactive controls).
    static let inkDim   = Color.black.opacity(0.45)
    /// Hairline separators on light glass.
    static let divider  = Color.black.opacity(0.12)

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
