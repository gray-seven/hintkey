enum Help {
    static let commands = ["apps", "list", "click", "type", "scroll", "focus", "doctor", "mcp"]

    static func text(for command: String?) -> String {
        switch command {
        case "apps": apps
        case "list": list
        case "click": click
        case "type": type
        case "scroll": scroll
        case "focus": focus
        case "doctor": doctor
        case "mcp": mcp
        default: main
        }
    }

    private static let main = """
        hintkey: see and click what is on a Mac screen, by label instead of by screenshot

        usage: hintkey <command> [options]

          apps      List running apps, or choose which ones agents may use
          list      List what can be clicked in an app
          click     Click an element by label or title
          type      Type text
          scroll    Scroll
          focus     Bring an app to the front
          doctor    Check the permission and the setup
          mcp       Run as an MCP server over stdio

        `hintkey <command> --help` explains each one. `hintkey --version` prints the version.

        Safety
          Only apps on the list of allowed apps can be read or used. The list starts empty, and only a person
          can add to it: hintkey apps allow <bundle id>
          click, type, scroll and focus ask before they act. --yes skips the question, never the list.
          Every action is logged without typed text or titles.

        Exit codes
          0  done
        \(codes)

        Errors go to stderr. With --json they look like this:
          {"error":{"code":"app_not_allowed","fix":"…","message":"…"},"schema":\(AgentService.schemaVersion)}
        """

    private static var codes: String {
        AgentError.Code.allCases
            .map { "  \($0.exitStatus)  \($0.rawValue): \($0.explanation)" }
            .joined(separator: "\n")
    }

    private static let common = """
          --app <app>         Bundle identifier such as com.apple.finder, or the exact name
          --json              Write JSON with a schema number
        """

    private static let asking = """
          --yes               Do not ask for confirmation
          --non-interactive   Never ask. Fails with exit code 5 if a person would have to confirm.
                              This is also what happens when stdin or stderr is not a terminal.
        """

    private static let apps = """
        usage: hintkey apps [--json]
               hintkey apps allow <app>
               hintkey apps remove <app>

        Without arguments, lists running apps and whether agents may use them. Apps without a Dock icon are
        listed once they are allowed.

        `allow` lets agents read the screen of an app and act in it. It always asks a person in a terminal, so
        there is no --yes. Take care with terminals, password managers and System Settings: whoever controls
        those controls the Mac.

        <app> is a bundle identifier, or the name of a running app.
        """

    private static let list = """
        usage: hintkey list --app <app> [--query <text>] [--json]

        Lists what can be clicked, in reading order, each with a short label. If a menu is open, lists only
        the menu. The contents of text fields are never read.

        \(common)
          --query <text>      Only elements whose title contains every word

        Labels depend on what is on screen. List again after every action.
        Chrome, Electron apps and the like describe their pages only on request. The first list of such an app
        makes that request, which can take a few seconds and lasts until the app quits.
        "complete" is false if the app answered too slowly and elements are missing.
        Frames are in points from the top left of the primary display.
        """

    private static let click = """
        usage: hintkey click <label or title> --app <app> [options]

        Clicks an element. A label from `hintkey list` wins over a title. If several elements match, nothing
        is clicked. The app comes to the front, and the pointer moves to the element.

        \(common)
          --label <label>     Only look for a label
          --query <text>      Only look for a title
          --expect <title>    Fail unless the element has this title. Catches labels from an old list.
          --right             Right-click
          --double            Double-click
          --move              Only move the pointer there
        \(asking)
        """

    private static let type = """
        usage: hintkey type <text> --app <app> [options]
               hintkey type --stdin --app <app> [options]

        Types into whatever has the keyboard in that app. Click a text field first. Line breaks press Return.
        Fails while an input method such as Telex or Pinyin is active, because it would change the text.

        \(common)
          --stdin             Read the text from stdin, so other processes cannot see it
        \(asking)

        Put -- before text that starts with a dash.
        """

    private static let scroll = """
        usage: hintkey scroll <up|down|left|right|top|bottom> --app <app> [options]

        \(common)
          --area <number>     From scroll_areas in `hintkey list`. Default: 1, the largest
          --pages <number>    How far. Default: 0.5. Not used for top and bottom.
        \(asking)
        """

    private static let focus = """
        usage: hintkey focus --app <app> [options]

        Brings an app to the front.

        \(common)
        \(asking)
        """

    private static let doctor = """
        usage: hintkey doctor [--json]

        Checks the Accessibility permission. If it is missing, names the switch a person has to turn on, and
        exits with code 3. Changes nothing and opens nothing.
        """

    private static let mcp = """
        usage: hintkey mcp [--yes]

        Runs an MCP server over stdio. Before every action it asks a person through the client (elicitation).
        If the client cannot ask, actions fail. --yes turns the questions off, never the list of apps.
        """
}
