import MatKit
import SwiftUI

/// The colours of MatFamily: its rosewood #b0506e (Matthix.Apps data/inventory/MatFamily.json).
enum FamilyTheme {
    /// The accent as a FILL, with white on it (5.2:1).
    static let fill = Color(hex: 0xB0506E)
    /// The accent for TEXT, symbols and the tint, on white and on black.
    static let text = Color(light: 0x9C3F5D, dark: 0xF2A3BB)
}
