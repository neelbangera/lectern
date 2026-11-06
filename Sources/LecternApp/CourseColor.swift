import AppKit
import SwiftUI

/// A course's colour, chosen in Settings or the sidebar's menu. Each has a light and a dark shade. New courses are given the first six in order before the blues, so a default colour isn't confused with the blue unwatched dot.
enum CourseColor: String, CaseIterable, Identifiable, Sendable {
    case orange, green, purple, pink, teal, yellow, lightBlue, blue, indigo, red, mint, brown

    /// The UserDefaults key the colours are saved under, as course id to colour name.
    static let defaultsKey = "courseColors"

    var id: Self { self }

    var title: String {
        switch self {
        case .lightBlue: "Light Blue"
        default: rawValue.capitalized
        }
    }

    /// The shade for the current appearance.
    var color: Color {
        let (light, dark) = shades
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        })
    }

    private var shades: (light: NSColor, dark: NSColor) {
        switch self {
        case .orange: (Self.rgb(0xA6_5A00), Self.rgb(0xE0_A060))
        case .green: (Self.rgb(0x3F_7D20), Self.rgb(0x9E_CE6A))
        case .purple: (Self.rgb(0x7A_4FC9), Self.rgb(0xBB_9AF7))
        case .pink: (Self.rgb(0xC4_314B), Self.rgb(0xF7_768E))
        case .teal: (Self.rgb(0x0A_7A7A), Self.rgb(0x5F_C4C0))
        case .yellow: (Self.rgb(0x8A_6D00), Self.rgb(0xE5_C07B))
        case .lightBlue: (Self.rgb(0x0A_6FA8), Self.rgb(0x7D_CFFF))
        case .blue: (Self.rgb(0x2E_5BD8), Self.rgb(0x7A_A2F7))
        case .indigo: (Self.rgb(0x4B_4FC9), Self.rgb(0x9A_A5FF))
        case .red: (Self.rgb(0xC0_392B), Self.rgb(0xFF_7B72))
        case .mint: (Self.rgb(0x1F_7A5C), Self.rgb(0x7F_D6B0))
        case .brown: (Self.rgb(0x8A_5A3C), Self.rgb(0xC8_A07E))
        }
    }

    private static func rgb(_ value: Int) -> NSColor {
        NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    /// The saved colours plus one for each course in `courseIDs` that has none: the first colour no course uses yet, or, once all are taken, the next in order.
    static func assigned(saved: [Int: CourseColor], courseIDs: [Int]) -> [Int: CourseColor] {
        var colors = saved
        for id in courseIDs where colors[id] == nil {
            let used = Set(colors.values)
            colors[id] = allCases.first { !used.contains($0) } ?? allCases[colors.count % allCases.count]
        }
        return colors
    }

    /// The colours saved in defaults. Unknown names are skipped.
    static func load(from defaults: UserDefaults) -> [Int: CourseColor] {
        let raw = defaults.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
        return raw.reduce(into: [:]) { colors, entry in
            if let id = Int(entry.key), let color = CourseColor(rawValue: entry.value) {
                colors[id] = color
            }
        }
    }

    /// Saves the colours to defaults.
    static func save(_ colors: [Int: CourseColor], to defaults: UserDefaults) {
        defaults.set(Dictionary(uniqueKeysWithValues: colors.map { (String($0.key), $0.value.rawValue) }), forKey: defaultsKey)
    }
}
