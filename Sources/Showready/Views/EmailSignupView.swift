#if os(macOS)
import SwiftUI
import AppKit
import ShowreadyCore

/// Sends an update-email sign-up to the owner's Google Form. Only the email and
/// the app version are sent; nothing about photos or listings.
enum EmailSignup {
    static let formURL = URL(string: "https://docs.google.com/forms/d/e/1FAIpQLSfp3qD9dkGp4q2VCoTlmvqo6qYx1-hf3Yl7t7ix_59s0w4ZsA/formResponse")!
    static let emailField = "entry.206005661"
    static let versionField = "entry.1513813170"

    static func isValid(_ email: String) -> Bool {
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let at = e.firstIndex(of: "@"), !e.contains(" ") else { return false }
        let domain = e[e.index(after: at)...]
        return at != e.startIndex && domain.contains(".") && !domain.hasSuffix(".")
    }

    static func submit(_ email: String) async throws {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        var parts = URLComponents()
        parts.queryItems = [
            URLQueryItem(name: emailField, value: email.trimmingCharacters(in: .whitespacesAndNewlines)),
            URLQueryItem(name: versionField, value: version),
        ]
        var req = URLRequest(url: formURL, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = (parts.percentEncodedQuery ?? "")
            .replacingOccurrences(of: "+", with: "%2B")
            .data(using: .utf8)
        let (_, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<400).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}

/// The one-time, optional "get update emails" sheet, shown after a few edits.
struct EmailSignupView: View {
    @EnvironmentObject var store: AppStore
    @State private var email = ""
    @State private var sending = false
    @State private var failed = false
    @State private var done = false

    var body: some View {
        VStack(spacing: 16) {
            LogoView(size: 48)
            if done {
                Text("Thanks! You're on the list.").font(.title3.weight(.semibold))
                Text("We'll email you when there's something new. You can unsubscribe any time.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Close") { store.finishEmailSignup() }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .keyboardShortcut(.defaultAction)
            } else {
                Text("Enjoying Show Ready?").font(.title2.weight(.semibold))
                Text("Leave your email to hear about new features and fixes. It's optional, we only send app news, and we won't share it.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("you@example.com", text: $email)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .onSubmit(send)
                if failed {
                    Text("Couldn't send it. Check your internet connection and try again.")
                        .font(.caption).foregroundStyle(.orange)
                }
                HStack(spacing: 12) {
                    Button("No Thanks") { store.finishEmailSignup() }
                        .controlSize(.large)
                        .keyboardShortcut(.cancelAction)
                    Button(action: send) {
                        if sending { ProgressView().controlSize(.small) } else { Text("Sign Me Up") }
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(sending || !EmailSignup.isValid(email))
                }
                Text("We'll only ask once.").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(28)
        .frame(width: 420)
        .interactiveDismissDisabled(sending)
    }

    private func send() {
        guard EmailSignup.isValid(email), !sending else { return }
        sending = true; failed = false
        Task {
            do {
                try await EmailSignup.submit(email)
                done = true
            } catch {
                failed = true
            }
            sending = false
        }
    }
}
#endif
