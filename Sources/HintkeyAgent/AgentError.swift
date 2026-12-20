/// Why a command failed. Every case has its own exit code and says what to do about it.
public struct AgentError: Error, Equatable, Sendable {
    public enum Code: String, CaseIterable, Sendable {
        case failed
        case usage
        case permissionMissing = "permission_missing"
        case appNotAllowed = "app_not_allowed"
        case confirmationRequired = "confirmation_required"
        case declined
        case notFound = "not_found"
        case ambiguous
        case screenChanged = "screen_changed"

        /// Part of the interface. Never renumber.
        public var exitStatus: Int32 {
            switch self {
            case .failed: 1
            case .usage: 2
            case .permissionMissing: 3
            case .appNotAllowed: 4
            case .confirmationRequired: 5
            case .declined: 6
            case .notFound: 7
            case .ambiguous: 8
            case .screenChanged: 9
            }
        }

        var explanation: String {
            switch self {
            case .failed: "something else went wrong"
            case .usage: "wrong arguments"
            case .permissionMissing: "the Accessibility permission is missing"
            case .appNotAllowed: "a person has not allowed this app"
            case .confirmationRequired: "a person has to confirm, and nobody can be asked"
            case .declined: "a person said no"
            case .notFound: "no such app, element or scroll area"
            case .ambiguous: "several elements match"
            case .screenChanged: "the element moved, vanished or is covered. Nothing was clicked"
            }
        }
    }

    public var code: Code
    public var message: String
    public var fix: String

    public init(_ code: Code, _ message: String, fix: String) {
        self.code = code
        self.message = message
        self.fix = fix
    }
}
