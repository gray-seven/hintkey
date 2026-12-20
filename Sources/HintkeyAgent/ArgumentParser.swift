/// Splits arguments into options, flags and the rest. Anything unknown is an error: a misspelled safety
/// option must not be ignored.
struct Arguments {
    var positional: [String] = []
    private var values: [String: String] = [:]
    private var flags: Set<String> = []

    init(_ arguments: some Sequence<String>, options: Set<String>, flags known: Set<String>) throws {
        var rest = Array(arguments)[...]
        while let next = rest.popFirst() {
            if next == "--" {
                positional += rest
                return
            }
            guard next.hasPrefix("-"), next != "-" else {
                positional.append(next)
                continue
            }
            let parts = next.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = String(parts[0])
            if known.contains(name), parts.count == 1 {
                flags.insert(name)
            } else if options.contains(name) {
                guard values[name] == nil else { throw Self.error("\(name) is given twice.") }
                guard let value = parts.count == 2 ? String(parts[1]) : rest.popFirst() else {
                    throw Self.error("\(name) needs a value.")
                }
                values[name] = value
            } else {
                throw Self.error("Unknown option \(AgentService.printable(next)).")
            }
        }
    }

    func has(_ flag: String) -> Bool { flags.contains(flag) }
    subscript(option: String) -> String? { values[option] }

    static func error(_ message: String) -> AgentError {
        AgentError(.usage, message, fix: "Run `hintkey --help`, or add --help to the command.")
    }
}
