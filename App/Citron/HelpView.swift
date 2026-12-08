import AppKit
import SwiftUI
import WebKit

/// Help → Citron Help (⌘?): the help pages bundled in the app (the same
/// pages as the website, so it works offline). Sidebar with the pages and a
/// search across all of them; links to other sites open in the browser.
struct HelpView: View {
    let model: AppModel
    @State private var search = ""
    @State private var selection: String?

    private var pages: [HelpPage] { HelpLibrary.shared.pages }

    private var shown: [HelpPage] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return pages }
        return pages.filter { $0.title.localizedCaseInsensitiveContains(query) || $0.text.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationSplitView {
            List(shown, selection: $selection) { page in
                Text(page.title).tag(page.file)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220)
            .overlay {
                if shown.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
        } detail: {
            if let url = HelpLibrary.shared.url(for: selection ?? "index.html") {
                HelpWebView(url: url, highlight: search) { file in selection = file }
            } else {
                ContentUnavailableView("Help isn't available", systemImage: "questionmark.circle",
                                       description: Text("The help pages are missing from this build. See ridzria.github.io/citron-irc instead."))
            }
        }
        .searchable(text: $search, placement: .sidebar, prompt: "Search Help")
        .navigationTitle("Citron Help")
        .onAppear { selection = model.helpPage ?? "index.html" }
        .onChange(of: model.helpPage) { _, page in
            if let page { selection = page }
        }
    }
}

struct HelpPage: Identifiable, Hashable {
    let file: String
    let title: String
    /// Plain text, for searching.
    let text: String
    var id: String { file }
}

/// The help pages in the app bundle (`site/help/*.html`).
@MainActor
final class HelpLibrary {
    static let shared = HelpLibrary()

    /// Order of the sidebar (the help home first).
    private static let order = [
        "index.html", "getting-started.html", "servers.html", "limechat.html", "channels.html",
        "commands.html", "shortcuts.html", "formatting.html", "themes.html", "notifications.html",
        "logs.html", "settings-backup.html", "privacy.html", "troubleshooting.html", "coming-soon.html",
    ]

    let folder: URL?
    let pages: [HelpPage]

    private init() {
        let site = Bundle.main.url(forResource: "site", withExtension: nil)
        folder = site?.appending(path: "help")
        var loaded: [HelpPage] = []
        if let folder {
            for file in Self.order {
                let url = folder.appending(path: file)
                guard let html = try? String(contentsOf: url, encoding: .utf8) else { continue }
                loaded.append(HelpPage(file: file, title: Self.title(in: html), text: Self.plainText(html)))
            }
        }
        pages = loaded
    }

    func url(for file: String) -> URL? {
        folder?.appending(path: file)
    }

    /// "<title>Servers and connecting — Citron Help</title>" → "Servers and connecting".
    private static func title(in html: String) -> String {
        guard let start = html.range(of: "<title>"), let end = html.range(of: "</title>", range: start.upperBound..<html.endIndex) else {
            return "Help"
        }
        let full = String(html[start.upperBound..<end.lowerBound])
        let short = full.components(separatedBy: " — ").first ?? full
        return short == "Citron Help" ? "Help Home" : short
    }

    /// The page's main text without tags (good enough for searching).
    private static func plainText(_ html: String) -> String {
        let main = html.range(of: "<main").map { String(html[$0.lowerBound...]) } ?? html
        return main.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&[a-z#0-9]+;", with: " ", options: .regularExpression)
    }
}

/// One help page. Links inside the help stay here; links elsewhere open in
/// the browser. The search text is highlighted on the page.
private struct HelpWebView: NSViewRepresentable {
    let url: URL
    let highlight: String
    /// A link inside the help was followed (keeps the sidebar in step).
    let onNavigate: (String) -> Void

    func makeNSView(context: Context) -> WKWebView {
        // Inside Citron the window has its own page list: hide the website's
        // header, page list and footer, and centre the page.
        let css = ".site-header,.help-nav,.site-footer,.skip-link{display:none!important}"
            + ".help-layout{display:block!important}main{max-width:760px;margin:0 auto!important;padding:24px 28px!important}"
        let script = WKUserScript(
            source: "var s=document.createElement('style');s.textContent='\(css)';document.documentElement.appendChild(s);",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.addUserScript(script)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        load(url, in: webView, context: context)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        // Compare paths: "#section" anchors on the same page aren't a new page.
        if context.coordinator.loadedURL?.path(percentEncoded: false) != url.path(percentEncoded: false) {
            load(url, in: webView, context: context)
        } else {
            context.coordinator.find(highlight, in: webView)
        }
        context.coordinator.highlight = highlight
        context.coordinator.onNavigate = onNavigate
    }

    private func load(_ url: URL, in webView: WKWebView, context: Context) {
        context.coordinator.loadedURL = url
        // Read access to the whole site folder (shared CSS and icon).
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent().deletingLastPathComponent())
    }

    func makeCoordinator() -> Coordinator {
        let coordinator = Coordinator()
        coordinator.onNavigate = onNavigate
        return coordinator
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        var loadedURL: URL?
        var highlight = ""
        var onNavigate: ((String) -> Void)?

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            guard let url = action.request.url else { return .cancel }
            if url.isFileURL {
                // Help pages stay here; the website's home page opens online.
                if url.deletingLastPathComponent().lastPathComponent == "help" { return .allow }
                if let website = URL(string: "https://ridzria.github.io/citron-irc/") {
                    NSWorkspace.shared.open(website)
                }
                return .cancel
            }
            if action.navigationType == .linkActivated {
                NSWorkspace.shared.open(url)
            }
            return .cancel
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loadedURL = webView.url ?? loadedURL
            if let file = webView.url?.lastPathComponent {
                onNavigate?(file)
            }
            find(highlight, in: webView)
        }

        func find(_ text: String, in webView: WKWebView) {
            let query = text.trimmingCharacters(in: .whitespaces)
            guard !query.isEmpty else { return }
            let configuration = WKFindConfiguration()
            configuration.wraps = true
            webView.find(query, configuration: configuration) { _ in }
        }
    }
}
