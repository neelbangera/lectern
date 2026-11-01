import Foundation

/// Turns display text into the lowercase, ASCII, hyphenated slugs used in file names.
public enum LibrarySlug {
    /// Slug for `text`, such as `graph-walks-bfs-and-dfs`. Text with no letters or digits becomes `untitled`.
    public static func make(_ text: String) -> String {
        var slug = ""
        for character in text.folding(options: .diacriticInsensitive, locale: nil).lowercased() {
            if character.isASCII, character.isLetter || character.isNumber {
                slug.append(character)
            } else if let last = slug.last, last != "-" {
                slug.append("-")
            }
        }
        while slug.last == "-" {
            slug.removeLast()
        }
        return slug.isEmpty ? "untitled" : slug
    }
}
