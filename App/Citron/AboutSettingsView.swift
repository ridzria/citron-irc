import AppKit
import SwiftUI

/// Settings → About: icon, version, updates, links and acknowledgments.
struct AboutSettingsView: View {
    @State private var showingAcknowledgments = false

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 96, height: 96)
                        .accessibilityHidden(true)
                    Text("Citron")
                        .font(.title.weight(.semibold))
                    Text(version)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text("A native IRC client for macOS. Free and open source.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Check for Updates…") { Updater.shared.checkForUpdates() }
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section {
                linkRow("Website", systemImage: "globe") {
                    NSWorkspace.shared.open(AppModel.websiteURL)
                }
                linkRow("Citron Help", systemImage: "questionmark.circle") {
                    AppModel.current?.showHelp()
                }
                linkRow("Report a Bug…", systemImage: "ladybug") {
                    AppModel.current?.reportBug()
                }
                linkRow("Join #citron on Libera.Chat", systemImage: "bubble.left.and.bubble.right") {
                    AppModel.current?.joinSupportChannel()
                }
            }

            Section {
                linkRow("Support Citron on Ko-fi", systemImage: "heart") {
                    NSWorkspace.shared.open(AppModel.supportURL)
                }
            } footer: {
                Text("Citron is an independent project, made by one developer. It's free and always will be.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                linkRow("Acknowledgments", systemImage: "doc.text") {
                    showingAcknowledgments = true
                }
            } footer: {
                Text("© 2026 ridzria. MIT License.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $showingAcknowledgments) {
            AcknowledgmentsView()
        }
    }

    private func linkRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The licences of what Citron includes (Acknowledgments.txt in the app).
private struct AcknowledgmentsView: View {
    @Environment(\.dismiss) private var dismiss

    private var text: String {
        guard let url = Bundle.main.url(forResource: "Acknowledgments", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "Acknowledgments couldn't be loaded."
        }
        return text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Acknowledgments")
                .font(.title2.weight(.semibold))
            ScrollView {
                Text(text)
                    .font(.callout.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 480)
    }
}
