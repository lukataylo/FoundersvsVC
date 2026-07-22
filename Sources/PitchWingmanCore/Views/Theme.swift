import SwiftUI

/// Helvetica + the warm off-white / red palette from the console design.
public enum Theme {
    public static let windowBG   = Color(red: 0.976, green: 0.968, blue: 0.957) // #F9F7F4
    public static let cardBG     = Color.white
    public static let border     = Color(red: 0.906, green: 0.894, blue: 0.875) // #E7E4DF
    public static let ink        = Color(red: 0.078, green: 0.078, blue: 0.078) // #141414
    public static let inkSoft    = Color(red: 0.541, green: 0.529, blue: 0.510) // #8A8782
    public static let accent     = Color(red: 0.957, green: 0.192, blue: 0.043) // #F4310B
    public static let tagBG      = Color(red: 0.925, green: 0.918, blue: 0.902) // #ECEAE6
}

public extension Font {
    /// Helvetica Neue at an explicit size/weight — the design font.
    static func hn(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Helvetica Neue", size: size).weight(weight)
    }
}
