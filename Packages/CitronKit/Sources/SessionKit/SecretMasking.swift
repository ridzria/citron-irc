import Foundation

/// Hides passwords in what you send to services (NickServ, ChanServ…), so
/// they don't appear in the message window or the logs. Only the copy that
/// Citron shows is changed; the server gets the real text.
public enum SecretMasking {
    public static let mask = "••••••"

    /// Services whose commands can carry passwords.
    static let services: Set<String> = ["nickserv", "chanserv", "hostserv", "operserv", "q", "x", "authserv"]

    public static func masked(target: String, text: String) -> String {
        let service = target.lowercased().split(separator: "@").first.map(String.init) ?? ""
        guard services.contains(service) else { return text }
        var words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard let first = words.first else { return text }
        let command = first.uppercased()
        // Word positions (0 = the command) that hold a secret.
        var secret: [Int] = []
        switch (service, command) {
        case ("chanserv", "IDENTIFY"):
            secret = [2]                              // IDENTIFY #channel password
        case ("chanserv", "SET"):
            if words.count > 2, ["PASSWORD", "PASS"].contains(words[2].uppercased()) { secret = [3] }
        case (_, "IDENTIFY"), (_, "ID"), (_, "LOGIN"), (_, "AUTH"):
            secret = [words.count - 1]                // [account] password — always the last word
        case (_, "REGISTER"):
            secret = service == "chanserv" ? [] : [1] // REGISTER password [email]
        case (_, "GHOST"), (_, "RECOVER"), (_, "RELEASE"), (_, "REGAIN"), (_, "GROUP"):
            secret = [2]                              // GHOST nick password
        case (_, "SET"), (_, "SASET"):
            if words.count > 1, ["PASSWORD", "PASS"].contains(words[1].uppercased()) { secret = [2] }
        case (_, "SETPASS"), (_, "RESETPASS"), (_, "VERIFY"), (_, "CONFIRM"), (_, "DROP"):
            secret = [words.count - 1]                // codes and passwords at the end
        default:
            break
        }
        var changed = false
        for index in secret where index > 0 && index < words.count && !words[index].isEmpty {
            words[index] = mask
            changed = true
        }
        return changed ? words.joined(separator: " ") : text
    }
}
