import Foundation

/// Which detected links Citron makes clickable. IRC is full of things that
/// look like addresses but aren't meant as links: hostmasks
/// ("~alice@3B63.IP") and server names ("irc.example.net"). So only text
/// written as a real link counts: with a scheme ("https://…", "irc://…"),
/// starting with "www.", or an explicit "mailto:".
public enum LinkRules {
    public static func shouldLink(_ matchedText: String) -> Bool {
        let text = matchedText.lowercased()
        return text.contains("://") || text.hasPrefix("www.") || text.hasPrefix("mailto:")
    }
}
