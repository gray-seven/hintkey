/// Assigns short, prefix-free labels to a number of targets.
///
/// Labels are a pure function of `(count, alphabet)`: scanning an unchanged window twice yields the same
/// labels, so muscle memory works. At most two label lengths are used, and the shorter ones come first.
public struct Labeler: Sendable {
    /// Easiest keys first. No W or M: they clog at label size.
    public static let defaultAlphabet = "fjdkslaghrueiovncpt"

    public let alphabet: [Character]

    /// Duplicate and non-alphanumeric characters are dropped. Fewer than two usable characters cannot
    /// encode more than one target, so the default alphabet is used instead.
    public init(alphabet: String = Labeler.defaultAlphabet) {
        let usable = Self.usable(alphabet)
        self.alphabet = Array(usable.count >= 2 ? usable : Self.defaultAlphabet)
    }

    /// Lowercase ASCII letters and digits, each once. Other characters cannot be typed on every keyboard.
    public static func usable(_ alphabet: String) -> String {
        var seen = Set<Character>()
        return alphabet.lowercased().filter {
            $0.isASCII && ($0.isLetter || $0.isNumber) && seen.insert($0).inserted
        }
    }

    public func labels(count: Int) -> [String] {
        guard count > 0 else { return [] }
        let base = alphabet.count

        // Every label of length `short`, some of which get expanded by one more character.
        var short = 1
        var capacity = base
        while capacity * base < count {
            capacity *= base
            short += 1
        }

        // Expanding one label removes it and adds `base` longer ones: a net gain of `base - 1`.
        let missing = max(0, count - capacity)
        let expanded = (missing + base - 2) / (base - 1)

        // Expand from the end of the alphabet, so the easiest keys stay short.
        var result: [String] = []
        result.reserveCapacity(count)
        for index in 0..<(capacity - expanded) {
            result.append(encode(index, length: short))
        }
        for index in (capacity - expanded)..<capacity {
            let prefix = encode(index, length: short)
            for character in alphabet { result.append(prefix + String(character)) }
        }
        return Array(result.prefix(count))
    }

    /// Every label of one or two characters. Enough for nearly all windows.
    public func commonLabels() -> [String] {
        labels(count: alphabet.count) + labels(count: alphabet.count * alphabet.count)
    }

    private func encode(_ value: Int, length: Int) -> String {
        var value = value
        var characters: [Character] = []
        for _ in 0..<length {
            characters.append(alphabet[value % alphabet.count])
            value /= alphabet.count
        }
        return String(characters.reversed())
    }
}

/// Tracks what has been typed against a set of labels.
public struct LabelMatcher: Sendable {
    public enum Outcome: Equatable, Sendable {
        /// Several labels still match.
        case pending
        /// The label at this index was completed.
        case matched(Int)
        /// No label continues this way. The character was ignored.
        case rejected
    }

    public let labels: [String]
    public private(set) var typed = ""

    public init(labels: [String]) {
        self.labels = labels
    }

    public mutating func type(_ character: Character) -> Outcome {
        let next = typed + character.lowercased()
        if let index = labels.firstIndex(of: next) {
            typed = next
            return .matched(index)
        }
        guard labels.contains(where: { $0.hasPrefix(next) }) else { return .rejected }
        typed = next
        return .pending
    }

    /// Returns false when there was nothing to delete.
    public mutating func deleteBackward() -> Bool {
        typed.popLast() != nil
    }
}
