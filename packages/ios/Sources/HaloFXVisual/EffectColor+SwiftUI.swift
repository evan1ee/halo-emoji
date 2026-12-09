import SwiftUI
import HaloFXCore

/// Drawing a plan colour (D1). A system colour draws as the platform's own (it follows the appearance, as before the
/// split); a literal draws as the sRGB colour it was written as.
extension EffectColor {
    package var swiftUI: Color {
        let base: Color = switch system {
        case .black: .black
        case .blue: .blue
        case .brown: .brown
        case .clear: .clear
        case .cyan: .cyan
        case .gray: .gray
        case .green: .green
        case .indigo: .indigo
        case .mint: .mint
        case .orange: .orange
        case .pink: .pink
        case .purple: .purple
        case .red: .red
        case .teal: .teal
        case .white: .white
        case .yellow: .yellow
        case nil: Color(red: red, green: green, blue: blue)
        }
        // `base` already carries the colour's own opacity: 0 for clear, 1 for the rest.
        return opacity == (system == .clear ? 0 : 1) ? base : base.opacity(opacity)
    }
}

extension EffectSoftShape.Stop {
    package init(color: EffectColor, alpha: Double) {
        self.init(color: color.swiftUI, alpha: alpha)
    }
}
