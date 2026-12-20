import Foundation

/// Filters targets by title. Case and diacritics are ignored: "cai dat" finds "Cài đặt".
public struct SearchFilter: Sendable {
    private let titles: [String]

    public init(titles: [String]) {
        self.titles = titles.map(Self.fold)
    }

    /// Indices of matching titles, best first. Every word of the query has to appear.
    /// An empty query matches nothing: highlighting the whole screen helps nobody.
    public func matches(_ query: String) -> [Int] {
        let query = Self.fold(query)
        let words = query.split(separator: " ")
        guard !words.isEmpty else { return [] }

        return titles.indices
            .compactMap { index -> (index: Int, rank: Int)? in
                let title = titles[index]
                guard words.allSatisfy({ title.contains($0) }) else { return nil }
                return (index, Self.rank(title, words.joined(separator: " ")))
            }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .map(\.index)
    }

    private static func rank(_ title: String, _ query: String) -> Int {
        if title == query { return 0 }
        if title.hasPrefix(query) { return 1 }
        if title.contains(" " + query) { return 2 }
        return 3
    }

    /// Whether two titles are the same, apart from case, diacritics and spaces.
    public static func isSame(_ a: String, _ b: String) -> Bool { fold(a) == fold(b) }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "đ", with: "d")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
